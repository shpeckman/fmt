# src/fmt/markdown/scanner.cr

require "./body"
require "./cursor"
require "./item"
require "./line"
require "./list"
require "./row"

module Fmt::Markdown
  # :nodoc:
  # Finds the block structure of a document line by line, as the CommonMark and GFM specifications define it: which
  # containers (block quotes and list items) a line is in, what its text is, where blocks meet and what lists there are.
  class Scanner
    # The last block in a container so far.
    private record Child, block : Block, list : List? = nil

    # The lines after any front matter.
    getter lines = [] of Line

    # Every list, after the lists it is in.
    getter lists = [] of List

    @cursor : Cursor

    # The open containers. Those that are nil are block quotes.
    @containers = [] of Item?

    # The last block in the document and in each open container.
    @children = [Child.new(Block::None)]

    @literal : Cursor::Fence | Cursor::Html | Nil = nil

    # Whether the current line ends a literal that is still open, by ending its container.
    @cut_off = false
    @math = false

    # The kind of the last line with text of its own, or blank where neither a paragraph nor a table can go on.
    @last = Line::Kind::Blank

    # Whether the paragraph has a line like a delimiter row that made no table. As on GitHub, no later one can.
    @tableless = false

    # Index of the line the last paragraph began at.
    @paragraph_index = 0

    # Of the current line, see `Line` and `Boundary`.
    @opens = false
    @quotes = 0
    @quotes_stop = 0
    @boundary : Boundary? = nil

    def initialize(source : String)
      @cursor = Cursor.new(source)
      Body.each_line(source) do |start, stop, next_start|
        @cursor.move(start, stop)
        @opens = false
        @boundary = nil
        kind = scan
        mark_tabs(start)
        @math = math_after?(kind)
        text_start = @cursor.text_start
        # As on GitHub, the indentation of a lazy line is part of its text.
        text_start -= 1 if kind.lazy? && @cursor.columns > 0
        @lines << Line.new(kind, start, text_start, stop, next_start, @opens, @quotes, @boundary)
      end
    end

    # Reads the current line and returns its kind.
    private def scan : Line::Kind
      matched = 0
      while matched < @containers.size && continues?(matched)
        matched += 1
      end
      inside = matched == @containers.size
      @quotes = (0...matched).count { |index| @containers[index].nil? }
      @quotes_stop = @cursor.offset

      @cut_off = !inside && !@literal.nil?
      if literal = @literal
        ended = !inside || @cursor.ends?(literal)
        @literal = nil if ended
        # The blank line that ends an HTML block is not in it.
        if inside && !(ended && @cursor.blank?)
          return literal.is_a?(Cursor::Fence) ? Line::Kind::Fence : Line::Kind::Html
        end
      end

      loop do
        columns = @cursor.indent
        if @cursor.blank?
          leave(matched) unless inside
          @last = Line::Kind::Blank
          return @opens ? Line::Kind::Marker : Line::Kind::Blank
        end
        break if columns >= Cursor::CODE_INDENT
        if @cursor.quote?
          leave(matched) unless inside
          open_quote
        elsif (marker = @cursor.list_marker) && !@cursor.break? && (marker.interrupts || !(paragraph? && inside))
          leave(matched) unless inside
          open_item(marker, columns)
        else
          break
        end
        inside = @opens = true
        @last = Line::Kind::Blank
      end

      kind = leaf(@cursor.columns, inside)
      unless inside
        return Line::Kind::Lazy if paragraph? && kind.paragraph?
        leave(matched)
      end
      update_children(kind, paragraph? && inside)
      @last = kind
    end

    private def paragraph? : Bool
      @last.paragraph?
    end

    private def leave(matched : Int32) : Nil
      @containers.truncate(0, matched)
      @children.truncate(0, matched + 1)
    end

    # Notes the block that a line of *kind* begins or changes.
    private def update_children(kind : Line::Kind, in_paragraph : Bool) : Nil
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
      (last + 1...@lines.size).each { |index| @lines[index] = @lines[index].copy_with(kind: Line::Kind::Code) }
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
    private def leaf(columns : Int32, inside : Bool) : Line::Kind
      in_paragraph = paragraph? && inside
      if columns >= Cursor::CODE_INDENT
        return paragraph? ? Line::Kind::Paragraph : Line::Kind::Code
      end
      if literal = @cursor.fence || @cursor.html(in_paragraph)
        @literal = literal unless literal.is_a?(Cursor::Html) && @cursor.ends?(literal)
        return literal.is_a?(Cursor::Fence) ? Line::Kind::Fence : Line::Kind::Html
      end
      return Line::Kind::Heading if @cursor.heading?
      return Line::Kind::Underline if in_paragraph && @cursor.underline?
      return Line::Kind::Break if @cursor.break?
      return Line::Kind::Row if inside && (@last.delimiter? || @last.row?)
      return Line::Kind::Paragraph unless in_paragraph && !@tableless && Row.delimiters?(@cursor.bytes, @cursor.text)
      header = @lines.last
      if (header.kind.paragraph? || header.kind.lazy?) && Row.delimiter?(@cursor.bytes, @cursor.text, header.text)
        @lines[-1] = header.copy_with(kind: Line::Kind::Header)
        return Line::Kind::Delimiter
      end
      @tableless = true
      Line::Kind::Paragraph
    end

    # Reads past what the container at *index* needs at the start of a line, if it is there.
    private def continues?(index : Int32) : Bool
      columns = @cursor.indent
      blank = @cursor.blank?
      unless item = @containers[index]
        return false if blank || columns >= Cursor::CODE_INDENT || !@cursor.quote?
        @cursor.read_quote
        return true
      end
      if columns >= item.columns
        item.runs << @cursor.text_start
      elsif !blank
        item.outside = Math.max(item.outside, columns)
        return false
      elsif @children[index + 1].block.none?
        # An item can begin with only one blank line.
        return false
      end
      @cursor.skip(item.columns)
      true
    end

    private def open_quote : Nil
      add_child(Child.new(Block::Plain))
      @cursor.read_quote
      open(nil)
    end

    # Opens the item of *marker*, which is indented by *columns*, in the list before it or in a new one.
    private def open_item(marker : Cursor::Marker, columns : Int32) : Nil
      last = @children.last.list
      if last && last.char == marker.char
        list = last
      else
        list = List.new(marker.char, last)
        @lists << list
        add_child(Child.new(Block::List, list))
      end
      span = Span.new(@cursor.text_start, @cursor.text_start + marker.size)
      @cursor.read(marker.size)
      spaces = @cursor.indent
      spaces = 1 if @cursor.blank? || spaces > Cursor::CODE_INDENT
      @cursor.skip(spaces)
      item = Item.new(span, marker.number, columns + marker.size + spaces, @math)
      list.items << item
      open(item)
    end

    private def open(container : Item?) : Nil
      @containers << container
      @children << Child.new(Block::None)
    end

    # Notes in which items a line that begins at *start* has a tab before its text.
    private def mark_tabs(start : Int32) : Nil
      return unless @cursor.tab_after?(start)
      @containers.each { |container| container.tabs = true if container }
    end

    # Whether the line after the current one, which is of *kind*, is between `$$`.
    private def math_after?(kind : Line::Kind) : Bool
      return false if kind.blank?
      return @math if kind.verbatim?
      @math ^ @cursor.math_fence?
    end
  end
end
