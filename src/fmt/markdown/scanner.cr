# src/fmt/markdown/scanner.cr

require "./row"

module Fmt::Markdown
  # :nodoc:
  # Finds the block structure of a document line by line, as the CommonMark and GFM specifications define it: which
  # containers (block quotes and list items) a line is in, what its text is, where blocks meet and what lists there are.
  class Scanner
    enum Kind : UInt8
      Blank
      # Only the markers of containers that begin here.
      Marker
      Paragraph
      # Goes on with a paragraph, without the markers of its containers.
      Lazy
      Heading
      # Makes the paragraph above it a heading.
      Underline
      Break
      # Indented code, with the blank lines in it.
      Code
      # Fenced code, with its fences and blank lines.
      Fence
      # HTML, with the blank lines in it.
      Html
      Header
      Delimiter
      Row

      # Whether every byte of the line counts.
      def verbatim? : Bool
        code? || fence? || html?
      end
    end

    enum Block : UInt8
      None
      # Paragraphs, tables, breaks and block quotes.
      Plain
      Heading
      List
      Code
      Html
    end

    # Where the block *after* begins below its sibling *before*. The markers of the block quotes both are in end at
    # *quotes_stop*. *in_item* tells that both are in a list item.
    record Boundary, before : Block, after : Block, quotes_stop : Int32, in_item : Bool

    # A line from *start* to its line ending at *stop*. Its text begins at *text_start*, after containers and
    # indentation. *opens* tells that the line begins a container, *quotes* how many block quotes it goes on with.
    record Line, kind : Kind, start : Int32, text_start : Int32, stop : Int32, next_start : Int32, opens : Bool,
      quotes : Int32, boundary : Boundary? do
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

    # The last block in a container so far.
    private record Child, block : Block, list : List? = nil

    # A code block opened by *size* times *char*.
    private record Fence, char : UInt8, size : Int32

    # An HTML block up to the line that matches *terminator*, or up to a blank line.
    private record Html, terminator : Regex?

    # A list marker of *size* characters, the last of which is *char*. Only some can end a paragraph.
    private record Marker, size : Int32, char : UInt8, number : Int32, interrupts : Bool

    # Columns of indentation that make code.
    private CODE_INDENT = 4

    private TAB = 4

    BYTE_ORDER_MARK = "\uFEFF"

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

    # The lines after any front matter.
    getter lines = [] of Line

    # Every list, after the lists it is in.
    getter lists = [] of List

    @bytes : Bytes

    # The open containers. Those that are nil are block quotes.
    @containers = [] of Item?

    # The last block in the document and in each open container.
    @children = [Child.new(Block::None)]

    @literal : Fence | Html | Nil = nil

    # Whether the current line ends a literal that is still open, by ending its container.
    @cut_off = false
    @paragraph = false
    @table = false
    @math = false

    # Whether the paragraph has a line like a delimiter row that made no table. As on GitHub, no later one can.
    @tableless = false

    # Index of the line the last paragraph began at.
    @paragraph_index = 0

    # Where the unread part of the line begins, as offset and column, and the column its containers end at. The latter
    # can be inside a tab.
    @offset = 0
    @column = 0
    @base = 0
    @stop = 0

    # The first character that is not blank from *@offset* on, set by `#indent`.
    @text_start = 0
    @text_column = 0

    # Of the current line, see `Line` and `Boundary`.
    @opens = false
    @quotes = 0
    @quotes_stop = 0
    @boundary : Boundary? = nil

    def initialize(@source : String)
      @bytes = @source.to_slice
      start = body_start
      while start < @bytes.size
        next_start = after_line(start)
        @stop = line_stop(start, next_start)
        @offset = start
        @column = @base = 0
        @opens = false
        @boundary = nil
        kind = scan
        mark_tabs(start)
        @math = math_after?(kind)
        @lines << Line.new(kind, start, @text_start, @stop, next_start, @opens, @quotes, @boundary)
        start = next_start
      end
    end

    # Reads the current line and returns its kind.
    private def scan : Kind
      matched = 0
      while matched < @containers.size && continues?(matched)
        matched += 1
      end
      inside = matched == @containers.size
      @quotes = (0...matched).count { |index| @containers[index].nil? }
      @quotes_stop = @offset

      @cut_off = !inside && !@literal.nil?
      if literal = @literal
        ended = !inside || ends?(literal)
        @literal = nil if ended
        # The blank line that ends an HTML block is not in it.
        if inside && !(ended && @text_start == @stop)
          return literal.is_a?(Fence) ? Kind::Fence : Kind::Html
        end
      end

      loop do
        columns = indent
        if @text_start == @stop
          leave(matched) unless inside
          @paragraph = @table = false
          return @opens ? Kind::Marker : Kind::Blank
        end
        break if columns >= CODE_INDENT
        if @bytes[@text_start] === '>'
          leave(matched) unless inside
          open_quote
        elsif (marker = list_marker) && !break? && (marker.interrupts || !(@paragraph && inside))
          leave(matched) unless inside
          open_item(marker, columns)
        else
          break
        end
        inside = @opens = true
        @paragraph = @table = false
      end

      kind = leaf(@text_column - @base, inside)
      unless inside
        return Kind::Lazy if @paragraph && kind.paragraph?
        leave(matched)
      end
      update_children(kind, @paragraph && inside)
      @paragraph = kind.paragraph?
      @table = kind.delimiter? || kind.row?
      kind
    end

    private def leave(matched : Int32) : Nil
      @containers.truncate(0, matched)
      @children.truncate(0, matched + 1)
    end

    # Notes the block that a line of *kind* begins or changes.
    private def update_children(kind : Kind, in_paragraph : Bool) : Nil
      case kind
      when .heading?   then add_child(Child.new(Block::Heading))
      when .fence?     then add_child(Child.new(Block::Code))
      when .html?      then add_child(Child.new(Block::Html))
      when .break?     then add_child(Child.new(Block::Plain))
      when .code?      then add_child(Child.new(Block::Code)) unless continue_code
      when .underline? then turn_into_heading
      when .paragraph?
        return if in_paragraph
        @paragraph_index = @lines.size
        @tableless = false
        add_child(Child.new(Block::Plain))
      end
    end

    # Makes *child* the last block of the innermost container.
    private def add_child(child : Child) : Nil
      before = @children.last.block
      # Between `$$` a blank line would end the formula, and after a literal that is cut off it would be part of it.
      unless @opens || @math || @cut_off || before.none?
        @boundary = Boundary.new(before, child.block, @quotes_stop, @containers.any? { |container| container })
      end
      @children[-1] = child
    end

    # Makes blank lines between the current line of indented code and the one before part of the code. Returns false if
    # there is none before.
    private def continue_code : Bool
      return false unless @children.last.block.code?
      last = @lines.rindex { |line| !line.kind.blank? }
      return false unless last && @lines[last].kind.code?
      (last + 1...@lines.size).each { |index| @lines[index] = @lines[index].copy_with(kind: Kind::Code) }
      true
    end

    private def turn_into_heading : Nil
      @children[-1] = Child.new(Block::Heading)
      line = @lines[@paragraph_index]
      return if line.opens?
      return unless boundary = line.boundary
      @lines[@paragraph_index] = line.copy_with(boundary: boundary.copy_with(after: Block::Heading))
    end

    # Returns the kind of the line's text, which is indented by *columns*. *inside* tells that the line is in all open
    # containers.
    private def leaf(columns : Int32, inside : Bool) : Kind
      if columns >= CODE_INDENT
        return @paragraph ? Kind::Paragraph : Kind::Code
      end
      if literal = fence || html(inside)
        @literal = literal unless literal.is_a?(Html) && ends?(literal)
        return literal.is_a?(Fence) ? Kind::Fence : Kind::Html
      end
      return Kind::Heading if heading?
      return Kind::Underline if @paragraph && inside && underline?
      return Kind::Break if break?
      return Kind::Row if @table && inside
      return Kind::Paragraph unless @paragraph && inside && !@tableless && Row.delimiters?(@bytes, text)
      header = @lines.last
      if header.kind.paragraph? && Row.delimiter?(@bytes, text, header.text)
        @lines[-1] = header.copy_with(kind: Kind::Header)
        return Kind::Delimiter
      end
      @tableless = true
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

    # Reads past what the container at *index* needs at the start of a line, if it is there.
    private def continues?(index : Int32) : Bool
      columns = indent
      blank = @text_start == @stop
      unless item = @containers[index]
        return false if blank || columns >= CODE_INDENT || !(@bytes[@text_start] === '>')
        read_quote
        return true
      end
      if columns >= item.columns
        item.runs << @text_start
      elsif !blank
        item.outside = Math.max(item.outside, columns)
        return false
      elsif @children[index + 1].block.none?
        # An item can begin with only one blank line.
        return false
      end
      @base += item.columns
      true
    end

    private def open_quote : Nil
      add_child(Child.new(Block::Plain))
      read_quote
      open(nil)
    end

    # Opens the item of *marker*, which is indented by *columns*, in the list before it or in a new one.
    private def open_item(marker : Marker, columns : Int32) : Nil
      last = @children.last.list
      if last && last.char == marker.char
        list = last
      else
        list = List.new(marker.char, last)
        @lists << list
        add_child(Child.new(Block::List, list))
      end
      span = Span.new(@text_start, @text_start + marker.size)
      read(marker.size)
      spaces = indent
      spaces = 1 if @text_start == @stop || spaces > CODE_INDENT
      @base += spaces
      item = Item.new(span, marker.number, columns + marker.size + spaces, @math)
      list.items << item
      open(item)
    end

    private def open(container : Item?) : Nil
      @containers << container
      @children << Child.new(Block::None)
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
      Marker.new(offset - @text_start, @bytes[offset - 1], number, number == 1 && !Span.new(offset, @stop).trim(@bytes).size.zero?)
    end

    private def fence : Fence?
      char = @bytes[@text_start]
      return unless char === '`' || char === '~'
      size = run(char)
      return if size < 3
      return if char === '`' && @bytes[@text_start + size...@stop].includes?(char)
      Fence.new(char, size)
    end

    # Returns the HTML block that begins at the text. A single tag only ends a paragraph if the line is not *inside* its
    # containers, as GitHub reads it.
    private def html(inside : Bool) : Html?
      return unless @bytes[@text_start] === '<'
      line = text_string
      HTML_LITERALS.each { |start, terminator| return Html.new(terminator) if start.matches?(line) }
      Html.new(nil) if HTML_BLOCK.matches?(line) || (!(@paragraph && inside) && HTML_TAG.matches?(line))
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

    # Notes in which items a line that begins at *start* has a tab before its text.
    private def mark_tabs(start : Int32) : Nil
      return unless @bytes[start...@text_start].includes?('\t'.ord.to_u8)
      @containers.each { |container| container.tabs = true if container }
    end

    # Whether the line after the current one, which is of *kind*, is between `$$`.
    private def math_after?(kind : Kind) : Bool
      return false if kind.blank?
      return @math if kind.verbatim?
      math = @math
      offset = @text_start
      while offset + 1 < @stop
        if @bytes[offset] === '$' && @bytes[offset + 1] === '$'
          math = !math
          offset += 1
        end
        offset += 1
      end
      math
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
