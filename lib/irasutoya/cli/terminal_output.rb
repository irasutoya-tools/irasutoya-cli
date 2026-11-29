# frozen_string_literal: true

module Irasutoya
  module Cli
    module TerminalOutput
      def self.escape_controls(value)
        message = value.to_s
        message = message.dup.force_encoding(Encoding::UTF_8) if message.encoding == Encoding::BINARY
        message.scrub.gsub(/\p{Cc}/) { |character| format('\\x%02X', character.ord) }
      end
    end
  end
end
