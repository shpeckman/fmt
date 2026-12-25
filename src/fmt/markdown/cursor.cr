# src/fmt/markdown/cursor.cr

require "./row"

module Fmt::Markdown
  # :nodoc:
  # Reads the markers of a line from left to right and tells what its text begins, without regard to other lines.
  class Cursor
    # A code block opened by *size* times *char*.
    record Fence, char : UInt8, size : Int32

    # An HTML block up to the line that matches *terminator*, or up to a blank line.
    record Html, terminator : Regex?

    # A list marker of *size* characters, the last of which is *char*. Only some can end a paragraph.
    record Marker, size : Int32, char : UInt8, number : Int32, interrupts : Bool

    # Columns of indentation that make code.
    CODE_INDENT = 4

    private TAB = 4

    # Starts of HTML blocks that can hold blank lines, with their terminators.
    private HTML_LITERALS = {
      {/\A<(?:pre|script|style|textarea)(?:[ \t>]|\z)/i, /<\/(?:pre|script|style|textarea)>/i},
      {/\A<!--/, /-->/},
      {/\A<\?/, /\?>/},
      {/\A<![A-Za-z]/, />/},
      {/\A<!\[CDATA\[/, /\]\]>/},
    }

    # Tags that start an HTML block up to a blank line.
    private HTML_BLOCK = %r{\A</?(?:address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|
      details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[1-6]|head|header|hr|html|
      iframe|legend|li|link|main|menu|menuitem|nav|noframes|ol|optgroup|option|p|param|search|section|summary|table|
      tbody|td|tfoot|th|thead|title|tr|track|ul)(?:[ \t]|/?>|\z)}ix

    # Any other tag alone on its line, which starts an HTML block too but cannot end a paragraph.
    private HTML_TAG = %r{\A<(?:[a-z][a-z0-9-]*(?:\s+[a-z_:][\w.:-]*(?:\s*=\s*(?:[^\s"'=<>`]+|'[^']*'|"[^"]*"))?)*\s*/?|
      /[a-z][a-z0-9-]*\s*)>[ \t]*\z}ix

    getter bytes : Bytes

    # Where the unread part of the line begins, as offset and column, and the column its containers end at. The latter
    # can be inside a tab.
    getter offset = 0
    @column = 0
    @base = 0
    getter stop = 0

    # The first character that is not blank from *@offset* on, set by `#indent`.
    getter text_start = 0
    @text_column = 0

    def initialize(@source : String)
      @bytes = @source.to_slice
    end

    # Moves to the line from *start* to *stop*.
    def move(start : Int32, @stop : Int32) : Nil
      @offset = start
      @column = @base = 0
    end

    def text : Span
      Span.new(@text_start, @stop)
    end

    # Moves to the first character that is not blank and returns the columns before it.
    def indent : Int32
      offset, column = @offset, @column
      while offset < @stop && Span.blank?(@bytes[offset])
        column += @bytes[offset] === '\t' ? TAB - column % TAB : 1
        offset += 1
      end
      @text_start, @text_column = offset, column
      column - @base
    end

    # Returns how many columns the text is indented in its containers.
    def columns : Int32
      @text_column - @base
    end

    # Moves the column the containers end at by *columns*.
    def skip(columns : Int32) : Nil
      @base += columns
    end

    # Whether nothing is left but blanks.
    def blank? : Bool
      @text_start == @stop
    end

    def quote? : Bool
      @bytes[@text_start] === '>'
    end

    def read_quote : Nil
      read(1)
      @base += 1 if @offset < @stop && Span.blank?(@bytes[@offset])
    end

    # Reads the blanks before the text and *size* characters of it.
    def read(size : Int32) : Nil
      @offset = @text_start + size
      @column = @base = @text_column + size
    end

    def list_marker : Marker?
      offset = @text_start
      first = @bytes[offset]
      number = 1
      unless first === '-' || first === '+' || first === '*'
        number = 0
        while offset < @stop && offset - @text_start < 9 && @bytes[offset].unsafe_chr.ascii_number?
          number = number * 10 + (@bytes[offset] - '0'.ord)
          offset += 1
        end
        return if offset == @text_start || offset == @stop || !(@bytes[offset] === '.' || @bytes[offset] === ')')
      end
      offset += 1
      return unless offset == @stop || Span.blank?(@bytes[offset])
      interrupts = number == 1 && !Span.new(offset, @stop).trim(@bytes).size.zero?
      Marker.new(offset - @text_start, @bytes[offset - 1], number, interrupts)
    end

    def fence : Fence?
      char = @bytes[@text_start]
      return unless char === '`' || char === '~'
      size = run(char)
      return if size < 3
      return if char === '`' && @bytes[@text_start + size...@stop].includes?(char)
      Fence.new(char, size)
    end

    # Returns the HTML block that begins at the text. A single tag alone on the line does not count
    # *in_paragraph*.
    def html(in_paragraph : Bool) : Html?
      return unless @bytes[@text_start] === '<'
      line = text_string
      HTML_LITERALS.each { |start, terminator| return Html.new(terminator) if start.matches?(line) }
      Html.new(nil) if HTML_BLOCK.matches?(line) || (!in_paragraph && HTML_TAG.matches?(line))
    end

    # Whether the current line is the last of the code block.
    def ends?(fence : Fence) : Bool
      return false if indent >= CODE_INDENT || @text_start == @stop
      size = run(fence.char)
      size >= fence.size && Span.new(@text_start + size, @stop).trim(@bytes).size.zero?
    end

    # Whether the current line is the last of the HTML block.
    def ends?(html : Html) : Bool
      indent
      (terminator = html.terminator) ? terminator.matches?(text_string) : @text_start == @stop
    end

    def heading? : Bool
      return false unless @bytes[@text_start] === '#'
      size = run(@bytes[@text_start])
      size <= 6 && (@text_start + size == @stop || Span.blank?(@bytes[@text_start + size]))
    end

    # Whether the text is a thematic break, such as `---` or `* * *`.
    def break? : Bool
      char = @bytes[@text_start]
      return false unless char === '-' || char === '*' || char === '_'
      count = 0
      (@text_start...@stop).each do |offset|
        if @bytes[offset] == char
          count += 1
        elsif !Span.blank?(@bytes[offset])
          return false
        end
      end
      count >= 3
    end

    # Whether the text makes the paragraph above it a heading.
    def underline? : Bool
      char = @bytes[@text_start]
      return false unless char === '=' || char === '-'
      Span.new(@text_start + run(char), @stop).trim(@bytes).size.zero?
    end

    # Returns how many times the text begins with *char*.
    private def run(char : UInt8) : Int32
      offset = @text_start
      while offset < @stop && @bytes[offset] == char
        offset += 1
      end
      offset - @text_start
    end

    # Whether a tab is between *start* and the text.
    def tab_after?(start : Int32) : Bool
      @bytes[start...@text_start].includes?('\t'.ord.to_u8)
    end

    # Whether the text has an odd number of `$$`.
    def math_fence? : Bool
      odd = false
      offset = @text_start
      while offset + 1 < @stop
        if @bytes[offset] === '$' && @bytes[offset + 1] === '$'
          odd = !odd
          offset += 1
        end
        offset += 1
      end
      odd
    end

    private def text_string : String
      @source.byte_slice(@text_start, @stop - @text_start)
    end
  end
end
