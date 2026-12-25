# src/fmt/markdown/item.cr

require "./row"

module Fmt::Markdown
  # :nodoc:
  class Item
    getter marker : Span
    getter number : Int32

    # Columns its content is indented.
    getter columns : Int32

    # Offsets of the first character after the item's indentation, for each line after the first.
    getter runs = [] of Int32

    # The most columns a line that ended the item, or went on with it lazily, was indented.
    property outside = 0

    # Whether a tab is in the indentation of a line, so that its width depends on its position.
    property? tabs = false

    # Whether the item begins between `$$`, where other renderers see a formula.
    getter? math : Bool

    def initialize(@marker, @number, @columns, @math)
    end
  end
end
