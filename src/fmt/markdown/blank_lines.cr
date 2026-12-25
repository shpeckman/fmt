# src/fmt/markdown/blank_lines.cr

require "./row"
require "./scanner"

module Fmt::Markdown
  # :nodoc:
  # Leaves one blank line where there are several, and puts one around headings, lists and code blocks. None is added
  # in list items, where it would add space between the items, or next to HTML, as comments can be about the next line.
  module BlankLines
    def self.format(source : String) : String
      bytes = source.to_slice
      copied = 0
      String.build(source.bytesize + source.bytesize // 16) do |io|
        previous = nil
        Scanner.new(source).lines.each do |line|
          if previous && previous.kind.blank?
            if line.kind.blank? && line.quotes == previous.quotes && !holds_item?(bytes, previous)
              io.write bytes[copied...line.start]
              copied = line.next_start
              next
            end
          elsif previous && (boundary = line.boundary) && spaced?(boundary)
            io.write bytes[copied...line.start]
            io.write bytes[line.start...boundary.quotes_stop]
            io.write bytes[previous.stop...previous.next_start]
            copied = line.start
          end
          previous = line
        end
        io.write bytes[copied..]
      end
    end

    # Whether the blank *line* keeps an item without text open, which the next one then ends. `Whitespace` leaves blanks
    # only in such lines.
    private def self.holds_item?(bytes : Bytes, line : Scanner::Line) : Bool
      line.stop > line.start && Span.blank?(bytes[line.stop - 1])
    end

    private def self.spaced?(boundary : Scanner::Boundary) : Bool
      return false if boundary.in_item || boundary.before.html? || boundary.after.html?
      spaced?(boundary.before) || spaced?(boundary.after)
    end

    private def self.spaced?(block : Scanner::Block) : Bool
      block.heading? || block.list? || block.code?
    end
  end
end
