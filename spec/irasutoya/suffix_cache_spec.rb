# frozen_string_literal: true

require 'irasutoya/cli/suffix_cache'

RSpec.describe Irasutoya::Cli::SuffixCache do
  it 'retains only the most recently saved hints as distinct names increase' do
    cache = described_class.new
    capacity = described_class::MAX_ENTRIES
    filenames = Array.new(capacity * 2) { |index| "image-#{index}.png" }
    filenames.each { |filename| cache[filename] = 1 }

    expect(filenames.map { |filename| cache[filename] }).to eq([0] * capacity + [1] * capacity)
  end

  it 'refreshes an updated hint without evicting another entry until a new name is saved' do
    stub_const("#{described_class}::MAX_ENTRIES", 2)
    cache = described_class.new
    cache['cat.json'] = 1
    cache['dog.json'] = 1
    cache['cat.json'] = 2
    expect(cache['dog.json']).to eq(1)

    cache['bird.json'] = 1

    expect(cache['cat.json']).to eq(2)
    expect(cache['dog.json']).to eq(0)
    expect(cache['bird.json']).to eq(1)
  end
end
