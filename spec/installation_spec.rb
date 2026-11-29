# frozen_string_literal: true

RSpec.describe 'Installation instructions' do
  let(:readme) { File.read(File.expand_path('../README.md', __dir__)) }

  it 'marks JSON Lines as checkout-only and links to setup and checkout examples' do
    features = readme[/^## Features\n(.*?)(?=^## |\z)/m, 1]
    jsonl = features[/^- `--jsonl`[^\n]*(?:\n  [^\n]*)*/]
    reference_url = 'https://github.com/irasutoya-tools/irasutoya-cli/blob/master/docs/usage.md#json-lines-output'
    reference = File.read(File.expand_path('../docs/usage.md', __dir__))
    examples = reference[/^### JSON Lines output\n(.*?)(?=^##|\z)/m, 1]

    expect(jsonl).to include('checkout only', '](#download-images-from-a-checkout)', "](#{reference_url})")
    expect(examples).to include('bundle exec exe/irasutoya random --jsonl')
    expect(examples).to match(/bundle exec exe\/irasutoya search .+ --jsonl/)
  end

  it 'documents the published gem Ruby requirement beside the installation command' do
    installation = readme[/^## Installation\n(.*?)(?=^## |\z)/m, 1]

    prerequisite = 'The RubyGems release (1.0.1) requires Ruby 3.1 or newer.'

    expect(installation).to include("#{prerequisite}\n\n```sh\n$ gem install irasutoya-cli\n")
  end

  it 'documents the checkout Ruby requirement from the current gemspec' do
    gemspec = Gem::Specification.load(File.expand_path('../irasutoya-cli.gemspec', __dir__))
    checkout = readme[/^## Download images from a checkout\n(.*?)(?=^## |\z)/m, 1]
    minimum = checkout.match(/^The checkout requires Ruby (\d+(?:\.\d+)+) or newer\./)

    expect(minimum).not_to be_nil
    expect(Gem::Requirement.new(">= #{minimum[1]}")).to eq(gemspec.required_ruby_version)
  end

  it 'limits the RubyGems quick start to commands supported by version 1.0.1' do
    quick_start = readme[/^## Quick Start\n(.*?)(?=^## |\z)/m, 1]
    commands = quick_start.scan(/(?:^\$ |`)(irasutoya [^\n`]+)/).flatten

    expect(commands).to contain_exactly("irasutoya search '猫'", 'irasutoya random', 'irasutoya help')
  end

  it 'sets up the checkout before running the download example' do
    checkout = readme[/^## Download images from a checkout\n(.*?)(?=^## |\z)/m, 1]
    commands = checkout.scan(/^\$ (.+)$/).flatten

    expect(commands).to eq([
      'git clone https://github.com/irasutoya-tools/irasutoya-cli.git',
      'cd irasutoya-cli',
      'bundle install',
      "bundle exec exe/irasutoya download 'PAGE_URL' --output ./images"
    ])
  end
end

RSpec.describe 'Getting started guide' do
  it 'runs the walkthrough download only after extracting a page URL' do
    guide = File.read(File.expand_path('../docs/getting-started.md', __dir__))
    commands = guide[/^### Chain search and download\n.*?^```sh\n(.*?)^```/m, 1]

    expect(commands).to include(<<~'SH')
      $ page_url=$(bundle exec exe/irasutoya search '猫' --jsonl | jq -ser '.[0].page_url // empty') &&
        bundle exec exe/irasutoya download "$page_url" --output ./images
    SH
  end
end
