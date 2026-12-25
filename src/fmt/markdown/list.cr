# src/fmt/markdown/list.cr

require "./item"

module Fmt::Markdown
  # :nodoc:
  class List
    # The bullet, or the character after the numbers.
    getter char : UInt8
    getter items = [] of Item

    # The list right before this one, with nothing but blank lines between them.
    getter previous : List?

    def initialize(@char, @previous)
    end

    def bullet? : Bool
      !(char === '.' || char === ')')
    end
  end
end
