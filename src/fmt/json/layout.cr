# src/fmt/json/layout.cr

module Fmt::JSON
  # :nodoc:
  #
  # The tokens of a JSON document, each with the line breaks that belong to it. Nesting is kept on a stack of its own, and
  # its depth is limited because the indentation of all levels together grows with its square.
  class Layout
    private WIDTH  =  120
    private INDENT =    2
    private DEPTH  = 1000
    private BOM    = "\uFEFF"

    private enum Expected
      Value
      ValueOrClose
      Key
      KeyOrClose
      Colon
      CommaOrClose
      End

      def to_s(io : IO) : Nil
        io << case self
        in Value        then "a value"
        in ValueOrClose then "a value or ']'"
        in Key          then "a string as key"
        in KeyOrClose   then "a string as key or '}'"
        in Colon        then "':'"
        in CommaOrClose then "',' or the closing bracket"
        in End          then "the end of the file"
        end
      end
    end

    private enum Kind : UInt8
      Open
      Close
      Comma
      Colon
      Scalar
    end

    # A piece of the source. *flat* is set on an opening bracket whose contents stay on its line, *blank* on a token below
    # a blank line.
    private record Token, kind : Kind, start : Int32, size : Int32, blank : Bool, flat : Bool = false

    # An object or array that is not closed yet: its opening token, the column of that, and the width and the number of
    # line breaks before it.
    private record Frame, token : Int32, closing : Char, column : Int64, width : Int64, breaks : Int32

    def initialize(@source : String)
      @bytes = @source.to_slice
      @position = @source.starts_with?(BOM) ? BOM.bytesize : 0
      @tokens = [] of Token
      @frames = [] of Frame
      # Line breaks so far.
      @breaks = 0
      # Width of all tokens so far as if on one line, and that width at the start of the current member.
      @width = 0_i64
      @member = 0_i64
      parse
    end

    def to_s(io : IO) : Nil
      line_end = line_end()
      indent = 0
      flat = 0
      io << BOM if @source.starts_with?(BOM)
      @tokens.each_with_index do |token, index|
        if token.kind.close? && flat == 0
          indent -= INDENT
          break_line(io, line_end, indent)
        end
        io.write @bytes[token.start, token.size]
        case token.kind
        in .open?
          if flat > 0 || token.flat
            flat += 1
          else
            indent += INDENT
            break_line(io, line_end, indent)
          end
        in .close?
          flat -= 1 if flat > 0
        in .comma?
          if flat > 0
            io << ' '
          else
            # Only a member that follows a comma keeps the blank line above it.
            io << line_end if @tokens[index + 1].blank
            break_line(io, line_end, indent)
          end
        in .colon?
          io << ' '
        in .scalar?
        end
      end
      io << line_end
    end

    private def parse : Nil
      expected = Expected::Value
      loop do
        breaks = @breaks
        skip_whitespace
        blank = @breaks - breaks >= 2
        char = peek
        return if char.nil? && expected.end?
        expected = case {expected, char}
                   when {Expected::ValueOrClose, ']'}, {Expected::KeyOrClose, '}'}
                     close(blank)
                   when {Expected::Value, _}, {Expected::ValueOrClose, _}
                     value(expected, char, blank)
                   when {Expected::Key, '"'}, {Expected::KeyOrClose, '"'}
                     scalar(blank) { skip_string }
                     Expected::Colon
                   when {Expected::Colon, ':'}
                     add(:colon, blank, 2)
                     Expected::Value
                   when {Expected::CommaOrClose, ','}
                     add(:comma, blank, 2)
                     @member = @width
                     @frames.last.closing == '}' ? Expected::Key : Expected::Value
                   when {Expected::CommaOrClose, @frames.last?.try(&.closing)}
                     close(blank)
                   else
                     fail_expecting(expected)
                   end
      end
    end

    private def value(expected : Expected, char : Char?, blank : Bool) : Expected
      case char
      when nil then fail_expecting(expected)
      when '{'
        open('}', blank)
        return Expected::KeyOrClose
      when '['
        open(']', blank)
        return Expected::ValueOrClose
      when '"'           then scalar(blank) { skip_string }
      when '-', '0'..'9' then scalar(blank) { skip_number }
      when 't'           then scalar(blank) { skip_word("true", expected) }
      when 'f'           then scalar(blank) { skip_word("false", expected) }
      when 'n'           then scalar(blank) { skip_word("null", expected) }
      else                    fail_expecting(expected)
      end
      after_value
    end

    private def after_value : Expected
      @frames.empty? ? Expected::End : Expected::CommaOrClose
    end

    private def open(closing : Char, blank : Bool) : Nil
      fail("nested more than #{DEPTH} levels deep") if @frames.size == DEPTH
      column = @frames.size.to_i64 * INDENT + @width - @member
      @frames << Frame.new(@tokens.size, closing, column, @width, @breaks)
      add(:open, blank, 1)
      @member = @width
    end

    private def close(blank : Bool) : Expected
      frame = @frames.pop
      empty = frame.token == @tokens.size - 1
      add(:close, blank, 1)
      # The last column is for the comma that may follow.
      fits = frame.breaks == @breaks && frame.column + @width - frame.width < WIDTH
      @tokens[frame.token] = @tokens[frame.token].copy_with(flat: true) if empty || fits
      after_value
    end

    # Adds a token of one byte, *width* columns wide with the space after it.
    private def add(kind : Kind, blank : Bool, width : Int32) : Nil
      @tokens << Token.new(kind, @position, 1, blank)
      @position += 1
      @width += width
    end

    # Adds the string, number or word that the block moves past.
    private def scalar(blank : Bool, & : ->) : Nil
      start = @position
      yield
      size = @position - start
      @tokens << Token.new(:scalar, start, size, blank)
      # Bytes that continue a character take no column.
      @width += @bytes[start, size].count { |byte| byte & 0xC0 != 0x80 }
    end

    # The next byte as a character, which tells ASCII characters apart from all others.
    private def peek : Char?
      @bytes[@position]?.try(&.unsafe_chr)
    end

    private def skip_whitespace : Nil
      while char = peek
        case char
        when '\n'            then @breaks += 1
        when ' ', '\t', '\r' then nil
        else                      return
        end
        @position += 1
      end
    end

    private def skip_string : Nil
      start = @position
      @position += 1
      loop do
        case char = peek
        when nil
          fail("string without closing quote", start)
        when '"'
          @position += 1
          return
        when '\\'
          skip_escape
        when .<(' ')
          fail("control character in string")
        else
          @position += 1
        end
      end
    end

    private def skip_escape : Nil
      start = @position
      @position += 1
      case peek
      when '"', '\\', '/', 'b', 'f', 'n', 'r', 't'
        @position += 1
      when 'u'
        @position += 1
        4.times do
          fail("invalid escape in string", start) unless peek.try(&.hex?)
          @position += 1
        end
      else
        fail("invalid escape in string", start)
      end
    end

    private def skip_number : Nil
      @position += 1 if peek == '-'
      if peek == '0'
        @position += 1
        fail("number with leading zero") if digit?
      else
        skip_digits
      end
      if peek == '.'
        @position += 1
        skip_digits
      end
      if peek == 'e' || peek == 'E'
        @position += 1
        @position += 1 if peek == '+' || peek == '-'
        skip_digits
      end
    end

    private def skip_digits : Nil
      fail("expected a digit, found #{found}") unless digit?
      while digit?
        @position += 1
      end
    end

    private def digit? : Bool
      peek.try(&.ascii_number?) || false
    end

    private def skip_word(word : String, expected : Expected) : Nil
      rest = @bytes[@position..]
      fail_expecting(expected) unless rest.size >= word.bytesize && rest[0, word.bytesize] == word.to_slice
      @position += word.bytesize
    end

    private def fail_expecting(expected : Expected) : NoReturn
      fail("expected #{expected}, found #{found}")
    end

    private def fail(message : String, position : Int32 = @position) : NoReturn
      before = @bytes[0, position]
      line = before.count('\n'.ord.to_u8) + 1
      start = before.rindex('\n'.ord.to_u8).try(&.+(1)) || (@source.starts_with?(BOM) ? BOM.bytesize : 0)
      column = @source.byte_slice(start, position - start).size + 1
      raise ArgumentError.new("syntax error at #{line}:#{column}: #{message}")
    end

    private def found : String
      return "the end of the file" unless peek
      Char::Reader.new(@source, @position).current_char.inspect
    end

    private def break_line(io : IO, line_end : String, indent : Int32) : Nil
      io << line_end
      indent.times { io << ' ' }
    end

    # The line end of the first line, for all lines.
    private def line_end : String
      index = @bytes.index('\n'.ord.to_u8)
      index && index > 0 && @bytes[index - 1] === '\r' ? "\r\n" : "\n"
    end
  end
end
