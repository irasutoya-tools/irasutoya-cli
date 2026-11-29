# frozen_string_literal: true

module Irasutoya
  module Cli
    module ListPageParser
      def parse_list_page(document:)
        document.css('.box').each do |card|
          url_anchor, title_anchor = card.css('a')
          card.remove_class('box') unless title_anchor && url_anchor['href']
        end
        super
      end
    end
  end
end
