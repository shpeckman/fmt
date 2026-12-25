# src/fmt/restructured_text/line.cr

module Fmt::RestructuredText
  # :nodoc:
  # A line without the blanks at its end, and its line ending. reStructuredText ignores these blanks everywhere, also in
  # literal blocks.
  record Line, text : String, ending : String do
    # Returns the lines of *source*. Lines without an ending get *newline*.
    def self.all(source : String, newline : String) : Array(Line)
      lines = Array(Line).new
      source.each_line(chomp: false) do |line|
        ending = line.ends_with?("\r\n") ? "\r\n" : line.ends_with?('\n') ? "\n" : ""
        text = line.byte_slice(0, line.bytesize - ending.bytesize).rstrip(" \t")
        lines << new(text, ending.empty? ? newline : ending)
      end
      lines
    end

    def blank? : Bool
      text.empty?
    end

    def to_s(io : IO) : Nil
      io << text << ending
    end
  end
end
