# frozen_string_literal: true

require 'irasutoya/cli/category_command'
require 'json'

RSpec.describe Irasutoya::Cli::CategoryCommand do
  let(:category) { instance_double(Irasutoya::Cli::Category, title: '正月') }

  describe '#list' do
    before { allow(Irasutoya::Cli::Category).to receive(:all).and_return([category]) }

    it 'prints each category title' do
      expect { described_class.new.list }.to output("正月\n").to_stdout
    end

    it 'escapes terminal controls in a category title' do
      allow(category).to receive(:title).and_return("猫\e[2J")

      expect { described_class.new.list }.to output("猫\\x1B[2J\n").to_stdout
    end

    it 'prints one JSON object per category with jsonl enabled' do
      expect { described_class.new(jsonl: true).list }.to output(%({"title":"正月"}\n)).to_stdout
    end
  end

  describe '#browse' do
    let(:links) { double('links') }

    it 'returns the matching category illustration links' do
      allow(Irasutoya::Cli::Category).to receive(:find).with('正月').and_return(category)
      allow(category).to receive(:fetch_irasuto_links).and_return(links)

      expect(described_class.new.browse('正月')).to eq(links)
    end

    it 'raises a Thor::Error naming the unmatched category' do
      allow(Irasutoya::Cli::Category).to receive(:find).with('missing').and_return(nil)

      expect { described_class.new.browse('missing') }.to raise_error(Thor::Error, 'Category not found: missing')
    end

    it 'escapes terminal controls in an unmatched category title' do
      allow(Irasutoya::Cli::Category).to receive(:find).with("猫\e[2J").and_return(nil)

      expect { described_class.new.browse("猫\e[2J") }
        .to raise_error(Thor::Error, 'Category not found: 猫\x1B[2J')
    end
  end

  describe 'browse with category URLs from the sidebar' do
    let(:listing_path) { '/search/label/New%20Year/?max-results=10' }
    let(:http) { instance_double(Net::HTTP, started?: true, finish: nil) }

    before do
      allow(Net::HTTP).to receive(:start).with('www.irasutoya.com', 443, any_args).and_return(http)
      stub_html('/', <<~HTML)
        <div id="sidebar-wrapper">
          <div class="widget">
            <h2>詳細カテゴリー</h2>
            <a href="https://#{listing_host}#{listing_path}">New Year</a>
          </div>
        </div>
      HTML
    end

    context 'with an off-site category URL' do
      let(:listing_host) { 'example.com' }

      it 'rejects the category before connecting to its host' do
        expect(Net::HTTP).not_to receive(:start).with(listing_host, any_args)

        expect { Irasutoya::Cli::Runner.new.browse('New Year') }
          .to raise_error(Thor::Error, 'HTML request must be on irasutoya.com or www.irasutoya.com')
      end
    end

    %w[irasutoya.com www.irasutoya.com].each do |host|
      context "with a category URL on #{host}" do
        let(:listing_host) { host }

        it 'fetches the listing with its original path and query' do
          listing_http = http
          if listing_host != 'www.irasutoya.com'
            listing_http = instance_double(Net::HTTP, started?: true, finish: nil)
            expect(Net::HTTP).to receive(:start).with(listing_host, 443, any_args).once.and_return(listing_http)
          end
          stub_html(listing_path, '<html></html>', listing_http)

          Irasutoya::Cli::Runner.new.browse('New Year')
          expect(listing_http).to have_received(:request_get).with(listing_path, 'Accept-Encoding' => 'identity').once
        end
      end
    end

    def stub_html(path, body, connection = http)
      response = Net::HTTPOK.new('1.1', '200', 'OK')
      allow(response).to receive(:read_body).and_yield(body)
      allow(connection).to receive(:request_get).with(path, 'Accept-Encoding' => 'identity').and_yield(response)
    end
  end
end
