# frozen_string_literal: true

require 'irasutoya/cli/illustration'

RSpec.describe 'Random selection feed' do
  let(:runner) { Irasutoya::Cli::Runner }
  let(:http) { instance_double(Net::HTTP) }
  let(:feed) { Net::HTTPOK.new('1.1', '200', 'OK') }
  let(:headers) { { 'Accept-Encoding' => 'identity' } }
  let(:feed_path) { %r{\A/feeds/posts/summary\?start-index=\d+&max-results=1&alt=json-in-script\z} }
  let(:feed_url) { 'http://www.irasutoya.com/cat.html' }
  let(:page_url) { 'https://www.irasutoya.com/cat.html' }
  let(:feed_limit) { Irasutoya::Cli::Illustration::MAX_FEED_BYTES }
  let(:error_message) { "Random selection feed response exceeds the #{feed_limit}-byte limit\n" }

  before do
    allow(Net::HTTP).to receive(:start).with('www.irasutoya.com', 443, use_ssl: true, max_retries: 0,
                                           ignore_eof: false).and_return(http)
    allow(http).to receive(:started?).and_return(true)
    allow(http).to receive(:finish)
    allow(http).to receive(:request_get).with(feed_path, headers).and_yield(feed)
  end

  it 'displays the selected illustration from a feed at the byte limit' do
    stub_successful_selection

    expect do
      allow($stdout).to receive(:tty?).and_return(false)
      runner.start(['random'])
    end.to output(/Page URL: +#{Regexp.escape(page_url)}/).to_stdout
  end

  it 'prints one JSON record with parsed metadata and ordered image URLs for the selected page' do
    stub_successful_selection
    expected = {
      'page_url' => page_url,
      'title' => '白い猫',
      'description' => "猫のイラスト\n別のポーズ",
      'image_urls' => %w[https://example.com/cat.png https://example.com/cat2.png]
    }

    expect { runner.start(%w[random --jsonl]) }
      .to output(satisfy { |stdout| stdout.lines.map { |line| JSON.parse(line) } == [expected] }).to_stdout
      .and output('').to_stderr
  end

  it 'rejects a declared oversized feed before reading its body' do
    feed['content-length'] = (feed_limit + 1).to_s
    expect(feed).not_to receive(:read_body)
    expect(JSON).not_to receive(:parse)

    expect_feed_failure(['random'])
  end

  it 'reports an invalid feed Content-Length as a CLI error' do
    feed['content-length'] = 'oops'
    expect(feed).not_to receive(:read_body)
    expect(http).to receive(:finish).once

    expect_feed_failure(%w[random --jsonl], "Random selection feed received a malformed HTTP response\n")
  end

  it 'reports a malformed feed header line as a CLI error' do
    expect(http).to receive(:request_get).with(feed_path, headers).and_raise(Net::HTTPBadResponse)
    expect(http).to receive(:finish).once

    expect_feed_failure(%w[random --jsonl], "Random selection feed received a malformed HTTP response\n")
  end

  it 'stops reading a chunked feed without Content-Length as soon as it crosses the limit' do
    feed['transfer-encoding'] = 'chunked'
    expect(http).to receive(:finish)
    expect(feed).to receive(:read_body) do |&read_chunk|
      read_chunk.call('a' * feed_limit)
      read_chunk.call('猫')
      raise 'Read continued past the feed byte limit'
    end
    expect(JSON).not_to receive(:parse)

    expect_feed_failure(%w[random --jsonl])
  end

  [['random'], %w[random --jsonl]].each do |args|
    it "rejects invalid UTF-8 in the alternate href for #{args.join(' ')}" do
      body = 'callback({"feed":{"entry":[{"link":[{"rel":"alternate","href":"%s"}]}]}});'
      href = "https://www.irasutoya.com/\xFF.html".b
      expect(feed).to receive(:read_body).and_yield(body % href)

      expect_feed_failure(args, "Random selection feed response contains invalid UTF-8\n")
    end
  end

  {
    'an empty feed' => ['callback({"feed":{"entry":[]}});', 'has no usable entry'],
    'an invalid entry' => ['callback({"feed":{"entry":[null]}});', 'has no usable entry'],
    'invalid JSONP' => ['callback({"feed":{}}', 'is not valid JSONP'],
    'invalid JSON' => ['callback({"feed":});', 'contains invalid JSON'],
    'a missing alternate link' => ['callback({"feed":{"entry":[{"link":[{"rel":"self"}]}]}});',
                                   'has no usable alternate link'],
    'an alternate link without an href' => ['callback({"feed":{"entry":[{"link":[{"rel":"alternate"}]}]}});',
                                            'has no usable alternate link']
  }.each do |description, (body, reason)|
    it "reports #{description}" do
      expect(feed).to receive(:read_body).and_yield(body)

      expect_feed_failure(%w[random --jsonl], "Random selection feed response #{reason}\n")
    end
  end

  context 'when the feed returns HTTP 206' do
    let(:feed) { Net::HTTPPartialContent.new('1.1', '206', 'Partial Content') }

    it 'rejects a partial feed with a usable alternate link before reading its body' do
      body = %Q(callback({"feed":{"entry":[{"link":[{"rel":"alternate","href":"#{feed_url}"}]}]}});)
      feed['content-range'] = "bytes 0-#{body.bytesize - 1}/#{body.bytesize + 1}"
      allow(feed).to receive(:read_body).and_yield(body)

      expect_feed_failure(%w[random --jsonl], "Random selection feed request failed (HTTP 206)\n")
      expect(feed).not_to have_received(:read_body)
    end
  end

  context 'when the feed returns HTTP 503' do
    let(:feed) { Net::HTTPServiceUnavailable.new('1.1', '503', 'Service Unavailable') }

    it 'reports the HTTP status without reading the response body' do
      expect(feed).not_to receive(:read_body)

      expect_feed_failure(%w[random --jsonl], "Random selection feed request failed (HTTP 503)\n")
    end
  end

  def stub_successful_selection
    jsonp = %({"feed":{"entry":[{"link":[{"rel":"self"},{"rel":"alternate","href":"#{feed_url}"}]}]}})
    body = "gdata.io.handleScriptLoaded(\n#{jsonp}\n);".ljust(feed_limit)
    feed['content-length'] = body.bytesize.to_s
    expect(feed).to receive(:read_body).and_yield(body[0, 32]).and_yield(body[32..])
    page = Net::HTTPOK.new('1.1', '200', 'OK')
    page['content-type'] = 'text/html; charset=UTF-8'
    expect(http).to receive(:request_get).with('/cat.html', headers).and_yield(page)
    allow(page).to receive(:read_body).and_yield(<<~HTML.b)
      <div class="post"><div class="title"><h2>白い猫</h2></div></div>
      <div class="entry">
        <div class="separator">
          <img src="//example.com/cat.png"><img data-src="placeholder.png"><img src="https://example.com/cat2.png">
        </div>
        <div class="separator">猫のイラスト&#10;別のポーズ</div>
      </div>
    HTML
  end

  def expect_feed_failure(args, message = error_message)
    expect(http).not_to receive(:request_get).with(/\.html/, headers)
    expect do
      expect { runner.start(args) }.to raise_error(SystemExit) { |error| expect(error.success?).to be false }
    end.to output(message).to_stderr.and output('').to_stdout
  end
end
