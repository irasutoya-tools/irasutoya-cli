# frozen_string_literal: true

RSpec.describe Irasutoya::Cli::HttpsUrl do
  [1, 65_535].each do |port|
    it "preserves explicit port #{port} for initial URLs and redirect targets" do
      origin = URI('https://www.irasutoya.com/cat.html')
      page_url = "https://www.irasutoya.com:#{port}/cat.html"
      image_url = "https://example.com:#{port}/image.png"

      expect(Irasutoya::Cli::PageUrl.parse(page_url).port).to eq(port)
      expect(described_class.parse(image_url).port).to eq(port)
      expect(described_class.resolve_redirect(origin, image_url).port).to eq(port)
    end
  end
end
