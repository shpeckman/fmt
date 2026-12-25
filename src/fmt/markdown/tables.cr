# src/fmt/markdown/tables.cr

require "../width"
require "./row"
require "./scanner"

module Fmt::Markdown
  # :nodoc:
  # Aligns the columns of tables. Rows GitHub does not show in full (more cells than the header) and rows without a
  # pipe stay as they are, and so do tables whose header could be taken for a delimiter row once it moves.
  module Tables
    private record Cell, span : Span, width : Int32
    private record Column, alignment : Alignment, width : Int32

    # A line to write, with the bytes to put before its first pipe.
    private record Entry, line : Scanner::Line, prefix : Span, cells : Array(Cell)

    def self.format(source : String) : String
      lines = Scanner.new(source).lines
      return source unless lines.any?(&.kind.header?)
      bytes = source.to_slice
      copied = 0
      String.build(source.bytesize + source.bytesize // 4) do |io|
        lines.each_with_index do |line, index|
          next if !line.kind.header? || Row.delimiters?(bytes, line.text)
          io.write bytes[copied...line.start]
          copied = write_table(io, bytes, lines, index)
        end
        io.write bytes[copied..]
      end
    end

    # Writes the table whose header is at *index* and returns the offset it ends at.
    private def self.write_table(io : IO, bytes : Bytes, lines : Array(Scanner::Line), index : Int32) : Int32
      header, delimiter = lines[index], lines[index + 1]
      # All lines are in the same containers, so one prefix fits them all, except a header that opens a container
      # itself, as in `- | a | b |`. A header that begins its paragraph stays where it is, as it could slide into the
      # item before it. One further down can be indented like code.
      prefix = header.opens? || continues?(lines, index) ? delimiter.prefix : header.prefix
      alignments = Row.cells(bytes, delimiter.text).map { |cell| Alignment.at?(bytes, cell) || Alignment::None }

      entries = [Entry.new(header, header.opens? ? header.prefix : prefix, measure(bytes, header.text))]
      stop = index + 2
      while (line = lines[stop]?) && line.kind.row?
        entries << Entry.new(line, prefix, measure(bytes, line.text))
        stop += 1
      end

      columns = alignments.map_with_index do |alignment, column|
        width = entries.max_of do |entry|
          fits?(bytes, entry, alignments.size) ? entry.cells[column]?.try(&.width) || 0 : 0
        end
        # At least one, as a centered delimiter cell takes three characters.
        Column.new(alignment, Math.max(width, 1))
      end

      entries.each_with_index do |entry, row|
        if fits?(bytes, entry, columns.size)
          io.write bytes[entry.prefix.start, entry.prefix.size]
          write_row(io, bytes, entry.cells, columns)
        else
          io.write bytes[entry.line.start...entry.line.stop]
        end
        io.write bytes[entry.line.stop...entry.line.next_start]
        next unless row == 0
        io.write bytes[prefix.start, prefix.size]
        write_delimiter(io, columns)
        io.write bytes[delimiter.stop...delimiter.next_start]
      end
      entries.size == 1 ? delimiter.next_start : entries.last.line.next_start
    end

    # Whether the line at *index*, which opens no container, goes on with a paragraph.
    private def self.continues?(lines : Array(Scanner::Line), index : Int32) : Bool
      index > 0 && (lines[index - 1].kind.paragraph? || lines[index - 1].kind.lazy?)
    end

    private def self.measure(bytes : Bytes, line : Span) : Array(Cell)
      cells = [] of Cell
      Row.each_cell(bytes, line) { |span| cells << Cell.new(span, Width.of(bytes[span.start, span.size])) }
      cells
    end

    private def self.fits?(bytes : Bytes, entry : Entry, columns : Int32) : Bool
      entry.cells.size <= columns && Row.piped?(bytes, entry.line.text)
    end

    private def self.write_row(io : IO, bytes : Bytes, cells : Array(Cell), columns : Array(Column)) : Nil
      io << '|'
      columns.each_with_index do |column, index|
        cell = cells[index]?
        space = column.width - (cell ? cell.width : 0)
        before = case column.alignment
                 in .none?, .left? then 0
                 in .right?        then space
                 in .center?       then space // 2
                 end
        pad(io, ' ', before + 1)
        io.write bytes[cell.span.start, cell.span.size] if cell
        pad(io, ' ', space - before + 1)
        io << '|'
      end
    end

    private def self.write_delimiter(io : IO, columns : Array(Column)) : Nil
      io << '|'
      columns.each do |column|
        io << (column.alignment.left? || column.alignment.center? ? ':' : '-')
        pad(io, '-', column.width)
        io << (column.alignment.right? || column.alignment.center? ? ':' : '-')
        io << '|'
      end
    end

    private def self.pad(io : IO, char : Char, count : Int32) : Nil
      count.times { io << char }
    end
  end
end
