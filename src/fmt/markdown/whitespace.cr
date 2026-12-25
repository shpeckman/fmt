# src/fmt/markdown/whitespace.cr

require "./row"
require "./scanner"

module Fmt::Markdown
  # :nodoc:
  # Removes blanks at line ends and blank lines at the end of the document, and ends it with one newline. Hard breaks
  # become two spaces. Code, HTML and front matter keep their blanks.
  module Whitespace
    def self.format(source : String) : String
      lines = Scanner.new(source).lines
      bytes = source.to_slice
      last = lines.rindex { |line| !line.kind.blank? }
      stop = last ? lines[last].stop : lines.first?.try(&.start) || bytes.size

      String.build(source.bytesize + 2) do |io|
        copied = 0
        # Whether an item without text can still be open, which blanks in blank lines decide.
        empty_item = false
        (0..last).each do |index|
          line = lines[index]
          empty_item = line.kind.marker? || (empty_item && line.kind.blank?)
          next if empty_item && line.kind.blank?
          text_stop, hard_break = line_end(bytes, lines, index)
          next if text_stop == line.stop
          io.write bytes[copied...text_stop]
          io << "  " if hard_break
          copied = line.stop
        end if last
        io.write bytes[copied...stop] if copied < stop
        # A document without lines is front matter, a byte order mark or empty. Only the first takes a newline.
        ended = last ? false : stop <= Body::BYTE_ORDER_MARK.bytesize || bytes[stop - 1] === '\n'
        io << newline(bytes) unless ended
      end
    end

    # Returns where the line at *index* ends without its blanks, and whether a hard break follows.
    private def self.line_end(bytes : Bytes, lines : Array(Line), index : Int32) : {Int32, Bool}
      line = lines[index]
      kept = {line.stop, false}
      return kept if line.kind.verbatim?

      stop = Span.new(line.start, line.stop).trim_end(bytes).stop
      return kept if stop == line.stop
      return {stop, false} unless goes_on?(lines, index)
      return {stop, true} if line.stop - stop >= 2 && bytes[line.stop - 1] === ' ' && bytes[line.stop - 2] === ' '
      # Without the blanks after it, a backslash would make a hard break.
      bytes[stop - 1] === '\\' ? kept : {stop, false}
    end

    # Whether the paragraph of the line at *index* has another line.
    private def self.goes_on?(lines : Array(Line), index : Int32) : Bool
      return false unless lines[index].kind.paragraph? || lines[index].kind.lazy?
      return false unless following = lines[index + 1]?
      following.kind.lazy? || (following.kind.paragraph? && !following.opens?)
    end

    # Returns the line ending of the document, by its first line.
    private def self.newline(bytes : Bytes) : String
      index = bytes.index('\n'.ord.to_u8)
      index && index > 0 && bytes[index - 1] === '\r' ? "\r\n" : "\n"
    end
  end
end
