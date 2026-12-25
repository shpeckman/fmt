# src/fmt/markdown/scanner.cr

require "./row"

module Fmt::Markdown
  # :nodoc:
  # Finds the block structure of a document line by line, as the CommonMark and GFM specifications define it: which
  # containers (block quotes and list items) a line is in, and whether it is text, part of a table or neither.
  class Scanner
    enum Kind : UInt8
      # Blank lines, headings, breaks, code and HTML.
      Other
      Paragraph
      Header
      Delimiter
      Row
    end

    # A line from *start* to its line ending at *stop*. Its text begins at *text_start*, after containers and
    # indentation. *opens* tells that the line begins a container.
    record Line, kind : Kind, start : Int32, text_start : Int32, stop : Int32, next_start : Int32, opens : Bool do
      def text : Span
        Span.new(text_start, stop)
      end

      def prefix : Span
        Span.new(start, text_start)
      end

      def opens? : Bool
        opens
      end
    end

    # A code block opened by *size* times *char*.
    private record Fence, char : UInt8, size : Int32

    # An HTML block up to the line that matches *terminator*, or up to a blank line.
    private record Html, terminator : Regex?

    # A list marker of *size* characters. Only some can end a paragraph.
    private record Marker, size : Int32, interrupts : Bool

    # Columns of indentation that make code.
    private CODE_INDENT = 4

    private TAB = 4

    # The container that is a block quote. Others are list items, by the columns their content is indented.
    private QUOTE = 0

    private BYTE_ORDER_MARK = "\uFEFF"

    # Opening lines of front matter with the lines that close it.
    private FRONT_MATTER = { {"---", {"---", "..."}}, {"+++", {"+++", "+++"}} }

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

    @bytes : Bytes
    @lines = [] of Line
    @containers = [] of Int32
    @literal : Fence | Html | Nil = nil
    @paragraph = false
    @table = false

    # Where the unread part of the line begins, as offset and column, and the column its containers end at. The latter
    # can be inside a tab.
    @offset = 0
    @column = 0
    @base = 0
    @stop = 0

    # The first character that is not blank from *@offset* on, set by `#indent`.
    @text_start = 0
    @text_column = 0

    def initialize(@source : String)
      @bytes = @source.to_slice
    end

    # Returns the lines after any front matter.
    def lines : Array(Line)
      start = body_start
      while start < @bytes.size
        next_start = after_line(start)
        @stop = line_stop(start, next_start)
        @offset = start
        @column = @base = 0
        kind, opens = scan
        @lines << Line.new(kind, start, @text_start, @stop, next_start, opens)
        start = next_start
      end
      @lines
    end

    # Returns the kind of the current line and whether it opens containers.
    private def scan : {Kind, Bool}
      matched = @containers.index { |container| !continues?(container) } || @containers.size
      inside = matched == @containers.size

      if literal = @literal
        if inside
          @literal = nil if ends?(literal)
          return {Kind::Other, false}
        end
        @literal = nil
      end

      opens = false
      loop do
        columns = indent
        if @text_start == @stop
          leave(matched) unless inside
          @paragraph = @table = false
          return {Kind::Other, opens}
        end
        break if columns >= CODE_INDENT
        container = open_container(columns, @paragraph && inside) || break
        leave(matched) unless inside
        @containers << container
        inside = opens = true
        @paragraph = @table = false
      end

      columns = @text_column - @base
      kind = leaf(columns, inside)
      if inside || !@paragraph || !kind.paragraph?
        leave(matched) unless inside
      else
        # A paragraph goes on without the markers of its containers, but a table does not.
        return {Kind::Other, false}
      end
      @paragraph = kind.paragraph?
      @table = kind.delimiter? || kind.row?
      {kind, opens}
    end

    private def leave(matched : Int32) : Nil
      @containers.truncate(0, matched)
    end

    # Returns the kind of the line's text, which is indented by *columns*. *inside* tells that the line is in all open
    # containers.
    private def leaf(columns : Int32, inside : Bool) : Kind
      if columns >= CODE_INDENT
        return @paragraph ? Kind::Paragraph : Kind::Other
      end
      if literal = fence || html
        @literal = literal unless literal.is_a?(Html) && ends?(literal)
        return Kind::Other
      end
      return Kind::Other if heading? || break? || (@paragraph && inside && underline?)
      return Kind::Row if @table && inside
      if @paragraph && inside && (header = @lines.last?) && header.kind.paragraph? &&
         Row.delimiter?(@bytes, text, header.text)
        @lines[-1] = header.copy_with(kind: Kind::Header)
        return Kind::Delimiter
      end
      Kind::Paragraph
    end

    private def text : Span
      Span.new(@text_start, @stop)
    end

    # Moves to the first character that is not blank and returns the columns before it.
    private def indent : Int32
      offset, column = @offset, @column
      while offset < @stop && Span.blank?(@bytes[offset])
        column += @bytes[offset] === '\t' ? TAB - column % TAB : 1
        offset += 1
      end
      @text_start, @text_column = offset, column
      column - @base
    end

    # Reads past what *container* needs at the start of a line, if it is there.
    private def continues?(container : Int32) : Bool
      columns = indent
      blank = @text_start == @stop
      if container == QUOTE
        return false if blank || columns >= CODE_INDENT || !(@bytes[@text_start] === '>')
        read_quote
      else
        return false unless blank || columns >= container
        @base += container
      end
      true
    end

    # Reads past the marker of a new container and returns it, if there is one after *columns* of indentation.
    private def open_container(columns : Int32, in_paragraph : Bool) : Int32?
      if @bytes[@text_start] === '>'
        read_quote
        return QUOTE
      end
      return unless marker = list_marker
      return if break? || (in_paragraph && !marker.interrupts)
      read(marker.size)
      spaces = indent
      spaces = 1 if @text_start == @stop || spaces > CODE_INDENT
      @base += spaces
      columns + marker.size + spaces
    end

    private def read_quote : Nil
      read(1)
      @base += 1 if @offset < @stop && Span.blank?(@bytes[@offset])
    end

    # Reads the blanks before the text and *size* characters of it.
    private def read(size : Int32) : Nil
      @offset = @text_start + size
      @column = @base = @text_column + size
    end

    private def list_marker : Marker?
      offset = @text_start
      first = @bytes[offset]
      interrupts = true
      unless first === '-' || first === '+' || first === '*'
        number = 0
        while offset < @stop && offset - @text_start < 9 && @bytes[offset].unsafe_chr.ascii_number?
          number = number * 10 + (@bytes[offset] - '0'.ord)
          offset += 1
        end
        return if offset == @text_start || offset == @stop || !(@bytes[offset] === '.' || @bytes[offset] === ')')
        interrupts = number == 1
      end
      offset += 1
      return unless offset == @stop || Span.blank?(@bytes[offset])
      Marker.new(offset - @text_start, interrupts && !Span.new(offset, @stop).trim(@bytes).size.zero?)
    end

    private def fence : Fence?
      char = @bytes[@text_start]
      return unless char === '`' || char === '~'
      size = run(char)
      return if size < 3
      return if char === '`' && @bytes[@text_start + size...@stop].includes?(char)
      Fence.new(char, size)
    end

    private def html : Html?
      return unless @bytes[@text_start] === '<'
      line = text_string
      HTML_LITERALS.each { |start, terminator| return Html.new(terminator) if start.matches?(line) }
      Html.new(nil) if HTML_BLOCK.matches?(line) || (!@paragraph && HTML_TAG.matches?(line))
    end

    # Whether the current line is the last of the code block.
    private def ends?(fence : Fence) : Bool
      return false if indent >= CODE_INDENT || @text_start == @stop
      size = run(fence.char)
      size >= fence.size && Span.new(@text_start + size, @stop).trim(@bytes).size.zero?
    end

    # Whether the current line is the last of the HTML block.
    private def ends?(html : Html) : Bool
      indent
      (terminator = html.terminator) ? terminator.matches?(text_string) : @text_start == @stop
    end

    private def heading? : Bool
      return false unless @bytes[@text_start] === '#'
      size = run(@bytes[@text_start])
      size <= 6 && (@text_start + size == @stop || Span.blank?(@bytes[@text_start + size]))
    end

    # Whether the text is a thematic break, such as `---` or `* * *`.
    private def break? : Bool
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
    private def underline? : Bool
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

    private def text_string : String
      @source.byte_slice(@text_start, @stop - @text_start)
    end

    # Returns the offset after the front matter, or after the byte order mark if there is none.
    private def body_start : Int32
      start = @source.starts_with?(BYTE_ORDER_MARK) ? BYTE_ORDER_MARK.bytesize : 0
      first = after_line(start)
      opening = line_at(start, first)
      _, closings = FRONT_MATTER.find { |line, _| line == opening } || return start
      offset = first
      while offset < @bytes.size
        next_start = after_line(offset)
        return next_start if closings.includes?(line_at(offset, next_start))
        offset = next_start
      end
      start
    end

    private def line_at(start : Int32, next_start : Int32) : String
      @source.byte_slice(start, line_stop(start, next_start) - start).rstrip
    end

    private def after_line(start : Int32) : Int32
      (@source.byte_index('\n'.ord, start) || return @bytes.size) + 1
    end

    # Returns where the line's ending, `\n` or `\r\n`, begins.
    private def line_stop(start : Int32, next_start : Int32) : Int32
      stop = next_start
      stop -= 1 if stop > start && @bytes[stop - 1] === '\n'
      stop -= 1 if stop > start && stop < next_start && @bytes[stop - 1] === '\r'
      stop
    end
  end
end
