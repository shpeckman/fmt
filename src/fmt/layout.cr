# src/fmt/layout.cr

require "docutil"
require "./line"
require "./text"

module Fmt
  # :nodoc:
  # Writes the top-level blocks of a document with one blank line between them.
  module Layout
    # Formats *source* by the *rules* of its format:
    #
    # - `regions(lines)` returns the top-level blocks.
    # - `heading?(lines, region)` returns the heading to write for a block, or `nil` to keep its lines.
    # - `ends_itself?(lines, region)` tells whether a block ends where it does whatever the next line holds.
    def self.format(source : String, rules) : String
      newline = Text.newline(source.to_slice)
      body = source.lchop(Text::BYTE_ORDER_MARK)
      lines = Line.all(body, newline)
      while lines.last?.try(&.blank?)
        lines.pop
      end

      String.build(source.bytesize) do |io|
        io << Text::BYTE_ORDER_MARK if body.bytesize < source.bytesize
        row = 0
        after_heading = false
        ended = false
        rules.regions(lines).each do |region|
          gap = lines[row...region.first]
          # Right below another block, readers may take a heading for more text of that block.
          clear = region.first == 0 || lines[region.first - 1].blank? || ended
          heading = rules.heading?(lines, region) if clear
          if gap.any? { |line| !line.blank? }
            gap.each { |line| io << line }
          elsif row > 0 ? (heading || after_heading || !gap.empty?) : starts_with_mark?(lines, region)
            io << newline
          end
          heading ? io << heading : lines[region.first..region.last].each { |line| io << line }
          row = region.last + 1
          after_heading = !heading.nil?
          ended = after_heading || (clear && rules.ends_itself?(lines, region))
        end
        lines[row..].each { |line| io << line }
      end
    end

    # Without the blank line before it, this mark would become the byte order mark of the document.
    private def self.starts_with_mark?(lines : Array(Line), region : DocUtil::Region) : Bool
      region.first > 0 && lines[region.first].text.starts_with?(Text::BYTE_ORDER_MARK)
    end
  end
end
