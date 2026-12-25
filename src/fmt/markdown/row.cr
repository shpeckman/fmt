# src/fmt/markdown/row.cr

module Fmt::Markdown
  # :nodoc:
  # A half-open range of bytes in a document.
  record Span, start : Int32, stop : Int32 do
    def size : Int32
      stop - start
    end

    # Returns the span without the spaces and tabs around its text in *bytes*.
    def trim(bytes : Bytes) : Span
      first, last = start, stop
      while first < last && Span.blank?(bytes[first])
        first += 1
      end
      Span.new(first, last).trim_end(bytes)
    end

    # Returns the span without the spaces and tabs at its end in *bytes*.
    def trim_end(bytes : Bytes) : Span
      last = stop
      while last > start && Span.blank?(bytes[last - 1])
        last -= 1
      end
      Span.new(start, last)
    end

    def self.blank?(byte : UInt8) : Bool
      byte === ' ' || byte === '\t'
    end
  end

  # :nodoc:
  # How a column is aligned, by the colons in its delimiter cell.
  enum Alignment : UInt8
    None
    Left
    Right
    Center

    # Returns the alignment the delimiter cell at *span* gives, or nil if it is not one.
    def self.at?(bytes : Bytes, span : Span) : self?
      first, last = span.start, span.stop
      return if first == last
      left = bytes[first] === ':'
      first += 1 if left
      right = last > first && bytes[last - 1] === ':'
      last -= 1 if right
      return if first == last
      (first...last).each { |offset| return unless bytes[offset] === '-' }
      if left
        right ? Center : Left
      else
        right ? Right : None
      end
    end
  end

  # :nodoc:
  # Splits lines of a table into cells. As on GitHub every pipe without a backslash separates cells, also in code.
  module Row
    # Yields the trimmed span of each cell in *line*. Only a pipe at its very start is an outer one, so blanks before it
    # make an empty cell.
    def self.each_cell(bytes : Bytes, line : Span, & : Span ->) : Nil
      line = line.trim_end(bytes)
      first = line.start
      first += 1 if line.size > 0 && bytes[first] === '|'
      each_pipe(bytes, Span.new(first, line.stop)) do |pipe|
        yield Span.new(first, pipe).trim(bytes)
        first = pipe + 1
      end
      yield Span.new(first, line.stop).trim(bytes) if first < line.stop
    end

    def self.cells(bytes : Bytes, line : Span) : Array(Span)
      cells = [] of Span
      each_cell(bytes, line) { |cell| cells << cell }
      cells
    end

    # Whether *line* holds a pipe that separates cells.
    def self.piped?(bytes : Bytes, line : Span) : Bool
      each_pipe(bytes, line) { return true }
      false
    end

    # Whether *line* is the delimiter row that makes *header* the header of a table.
    def self.delimiter?(bytes : Bytes, line : Span, header : Span) : Bool
      return false unless delimiters?(bytes, line) && piped?(bytes, line) && piped?(bytes, header)
      columns = 0
      each_cell(bytes, line) { columns += 1 }
      each_cell(bytes, header) { columns -= 1 }
      columns == 0
    end

    # Whether every cell of *line* is one of a delimiter row, whatever is above it.
    def self.delimiters?(bytes : Bytes, line : Span) : Bool
      each_cell(bytes, line) { |cell| return false unless Alignment.at?(bytes, cell) }
      true
    end

    private def self.each_pipe(bytes : Bytes, line : Span, & : Int32 ->) : Nil
      offset = line.start
      while offset < line.stop
        case bytes[offset]
        when '\\' then offset += 1
        when '|'  then yield offset
        end
        offset += 1
      end
    end
  end
end
