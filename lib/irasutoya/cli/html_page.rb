# frozen_string_literal: true

require 'net/http'
require 'open-uri'
require 'timeout'
require 'irasutoya/cli/https_url'
require 'irasutoya/cli/page_url'
require 'irasutoya/cli/transfer_deadline'
require 'irasutoya/cli/response_body'
require 'irasutoya/cli/session_cache'

module Irasutoya
  module Cli
    module HtmlPage
      MAX_BYTES = 2 * 1024 * 1024
      MAX_REDIRECTS = 5
      FETCH_TIMEOUT = 60
      REDIRECT_CODES = %w[301 302 303 307 308].freeze

      class Error < StandardError; end

      def self.with_sessions
        # Search and detail fetches reach this module through different receivers.
        previous = Thread.current[:irasutoya_html_sessions]
        sessions = Thread.current[:irasutoya_html_sessions] = SessionCache.new
        yield
      ensure
        Thread.current[:irasutoya_html_sessions] = previous
        sessions&.close
      end

      def fetch_page_and_parse(url)
        uri = HttpsUrl.parse(url)
        raise Error, 'HTML request must be on irasutoya.com or www.irasutoya.com' unless PageUrl.allowed_host?(uri.host)

        fetch = TransferDeadline.new
        sessions = Thread.current[:irasutoya_html_sessions]
        fetch.run(FETCH_TIMEOUT, Error, 'HTML fetch deadline exceeded') { fetch_html(uri, fetch, sessions) }
      end

      def parse_show_page(document:)
        return super unless document.url

        base = URI.parse(document.url)
        document.css('.entry img[src]').each { |image| image['src'] = resolve_image_source(base, image['src']) }
        super
      end

      private

      def resolve_image_source(base, source)
        reference = URI.parse(source)
        return source if reference.absolute? || source.empty?

        (base + reference).to_s
      rescue URI::Error
        source
      end

      def fetch_html(uri, fetch, sessions)
        MAX_REDIRECTS.downto(0) do |remaining|
          document = nil
          redirect = request_html(uri, fetch, sessions) { |response, http| document = parse_html(response, http, uri) }
          return document if document
          raise Error, 'Too many HTML redirects' if remaining.zero?

          uri = html_redirect(uri, redirect['location'])
        end
      end

      def request_html(uri, fetch, sessions, &)
        get_html(uri, fetch, sessions, &)
      rescue EOFError, SocketError, Timeout::Error, Net::HTTPExceptions, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError,
             OpenSSL::SSL::SSLError, Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::ECONNABORTED,
             Errno::EPIPE, Errno::ETIMEDOUT, Errno::EHOSTUNREACH, Errno::ENETUNREACH => e
        raise Error, case e
                     when EOFError then "Incomplete HTML response from #{uri}"
                     when SocketError then "Could not resolve host for #{uri}"
                     when Timeout::Error then "HTML request timed out for #{uri}"
                     when Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError then "Malformed HTTP response from #{uri}"
                     end || "Could not fetch #{uri}: #{e.message}"
      end

      def get_html(uri, fetch, sessions)
        with_page_connection(uri, sessions) do |http|
          redirect = nil
          with_html_response(uri, fetch, http) do |response|
            next yield response, http unless REDIRECT_CODES.include?(response.code)

            redirect = response
            return redirect unless response['content-length'] == '0' && !response.key?('transfer-encoding')
          end
          redirect
        end
      end

      def with_html_response(uri, fetch, http, &)
        fetch.with_connection(http) { http.request_get(uri.request_uri, 'Accept-Encoding' => 'identity', &) }
      end

      def with_page_connection(uri, sessions, &)
        options = { use_ssl: true, max_retries: 0, ignore_eof: false }
        return Net::HTTP.start(uri.hostname, uri.port, **options, &) unless sessions

        origin = [uri.scheme, uri.hostname.downcase, uri.port]
        http = sessions.fetch(origin) { Net::HTTP.start(uri.hostname, uri.port, **options) }
        completed = false
        yield(http).tap { completed = true }
      ensure
        sessions&.discard(origin) unless completed
      end

      def parse_html(response, http, uri)
        if response.code == '206' || !response.is_a?(Net::HTTPSuccess)
          raise OpenURI::HTTPError.new("#{response.code} #{response.message} for #{uri}", nil)
        end

        limit_error = Error.new("HTML response exceeds the #{MAX_BYTES}-byte limit")
        html = ResponseBody.read(response, http, max_bytes: MAX_BYTES, limit_error: limit_error)
        Nokogiri::HTML.parse(html, uri.to_s, html_charset(response))
      end

      def html_charset(response)
        metadata = StringIO.new
        OpenURI::Meta.init(metadata)
        metadata.meta_add_field('content-type', response['content-type']) if response['content-type']
        metadata.charset
      end

      def html_redirect(uri, location)
        target = HttpsUrl.resolve_redirect(uri, location)
        return target if PageUrl.allowed_host?(target.host)

        raise Error, 'HTML redirect must be on irasutoya.com or www.irasutoya.com'
      rescue HttpsUrl::InvalidRedirect
        raise Error, 'Invalid HTTPS redirect for HTML page'
      end
    end
  end
end
