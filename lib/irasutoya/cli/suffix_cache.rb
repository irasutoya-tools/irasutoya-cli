# frozen_string_literal: true

module Irasutoya
  module Cli
    class SuffixCache
      MAX_ENTRIES = 1024

      def initialize
        @suffixes = {}
      end

      def [](filename)
        @suffixes.fetch(filename, 0)
      end

      def []=(filename, next_suffix)
        @suffixes.delete(filename)
        @suffixes.shift if @suffixes.size >= MAX_ENTRIES
        @suffixes[filename] = next_suffix
      end
    end
  end
end
