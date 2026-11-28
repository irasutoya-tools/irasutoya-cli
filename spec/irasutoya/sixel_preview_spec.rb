# frozen_string_literal: true

require 'irasutoya'
require 'irasutoya/cli/illustration'
require 'irasutoya/cli/preview'
require 'rbconfig'
require 'tempfile'
require 'tmpdir'

RSpec.describe 'Sixel image previews' do
  let(:png) { ChunkyPNG::Image.new(1, 1, ChunkyPNG::Color.rgb(12, 34, 56)).to_blob }

  before do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with('TERM_PROGRAM', nil).and_return(nil)
    allow(TerminalImage).to receive(:which).and_call_original
  end

  it 'renders sixel output over standard input when the preview directory contains a space' do
    with_img2sixel('STDOUT.binmode; STDOUT.write("sixel:#{STDIN.binmode.read.bytesize}")') do
      with_preview_file(png) do |file|
        expect { Irasutoya::Cli::Preview.show(file) }.to output("sixel:#{png.bytesize}\n").to_stdout
      end
    end
  end

  it 'raises a renderer error instead of printing a blank preview when img2sixel fails' do
    with_img2sixel('exit 1') do
      with_preview_file(png) do |file|
        expect { Irasutoya::Cli::Preview.show(file) }
          .to raise_error(TerminalImage::UnsupportedTerminal, 'img2sixel could not render the preview')
      end
    end
  end

  it 'renders sixel output when the img2sixel executable path contains a space' do
    with_img2sixel('STDOUT.write("sixel")', directory_name: 'sixel tools') do
      with_preview_file(png) do |file|
        expect { Irasutoya::Cli::Preview.show(file) }.to output("sixel\n").to_stdout
      end
    end
  end

  it 'raises a renderer error instead of a system error when img2sixel disappears before it runs' do
    with_img2sixel('exit 0') do |script|
      File.delete(script)
      with_preview_file(png) do |file|
        expect { Irasutoya::Cli::Preview.show(file) }
          .to raise_error(TerminalImage::UnsupportedTerminal, 'img2sixel could not render the preview')
      end
    end
  end

  it 'warns that img2sixel exceeded the preview deadline' do
    stub_const('Irasutoya::Cli::Preview::SIXEL_TIMEOUT', 0.5)
    with_img2sixel('sleep 10') do
      expect_preview_warning('img2sixel preview deadline exceeded')
    end
  end

  it 'warns that img2sixel exceeded the preview byte limit' do
    stub_const('Irasutoya::Cli::Preview::MAX_SIXEL_BYTES', 64)
    with_img2sixel("STDOUT.write('a' * 65)") do
      expect_preview_warning('img2sixel output exceeds the 64-byte preview limit')
    end
  end

  def expect_preview_warning(message)
    url = 'https://example.com/image.png'
    result = Irasutoya::Irasuto.new(url: 'https://example.com/', title: 'Preview', description: '', image_urls: [url])
    allow(Irasutoya::Cli::Illustration).to receive(:random).and_return(result)
    transfer_class = Irasutoya::Cli::ImageTransfer
    transfer = instance_double(transfer_class)
    allow(transfer_class).to receive(:with_sessions).and_yield(transfer)
    allow(transfer).to receive(:copy) { |_url, file, max_bytes:| file.write(png) }

    runner = Irasutoya::Cli::Runner.new([], {}, shell: Thor::Shell::Basic.new)
    expect do
      allow($stdout).to receive(:tty?).and_return(true)
      runner.random
    end.to output(/#{Regexp.escape("warn: Could not preview #{url}: #{message}")}$/).to_stdout
  end

  def with_img2sixel(code, directory_name: 'bin')
    Dir.mktmpdir do |dir|
      bin_dir = File.join(dir, directory_name)
      Dir.mkdir(bin_dir)
      script = File.join(bin_dir, 'img2sixel')
      File.write(script, "#!#{RbConfig.ruby}\n#{code}\n")
      File.chmod(0o755, script)
      allow(TerminalImage).to receive(:which).with('img2sixel').and_return(script)
      yield script
    end
  end

  def with_preview_file(data)
    Dir.mktmpdir do |dir|
      tmpdir_with_space = File.join(dir, 'irasutoya preview')
      Dir.mkdir(tmpdir_with_space)
      Tempfile.create('', tmpdir_with_space, binmode: true) do |file|
        file.write(data)
        file.rewind
        yield file
      end
    end
  end
end
