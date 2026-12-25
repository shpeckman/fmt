# src/fmt/markdown/body.cr

module Fmt::Markdown
  # :nodoc:
  # Splits a document into lines, without its front matter or byte order mark.
  module Body
    BYTE_ORDER_MARK = "\uFEFF"

    # Opening lines of front matter with the lines that close it.
    private FRONT_MATTER = { {"---", {"---", "..."}}, {"+++", {"+++", "+++"}} }

    # Yields where each line starts, where its line ending begins and where the next line starts.
    def self.each_line(source : String, & : Int32, Int32, Int32 ->) : Nil
      bytes = source.to_slice
      start = self.start(source)
      while start < bytes.size
        next_start = after_line(source, start)
        yield start, line_stop(bytes, start, next_start), next_start
        start = next_start
      end
    end

    # Returns the offset after the front matter, or after the byte order mark if there is none.
    private def self.start(source : String) : Int32
      start = source.starts_with?(BYTE_ORDER_MARK) ? BYTE_ORDER_MARK.bytesize : 0
      first = after_line(source, start)
      opening = line_at(source, start, first)
      _, closings = FRONT_MATTER.find { |line, _| line == opening } || return start
      offset = first
      while offset < source.bytesize
        next_start = after_line(source, offset)
        return next_start if closings.includes?(line_at(source, offset, next_start))
        offset = next_start
      end
      start
    end

    private def self.line_at(source : String, start : Int32, next_start : Int32) : String
      source.byte_slice(start, line_stop(source.to_slice, start, next_start) - start).rstrip
    end

    private def self.after_line(source : String, start : Int32) : Int32
      (source.byte_index('\n'.ord, start) || return source.bytesize) + 1
    end

    # Returns where the line's ending, `\n` or `\r\n`, begins.
    private def self.line_stop(bytes : Bytes, start : Int32, next_start : Int32) : Int32
      stop = next_start
      stop -= 1 if stop > start && bytes[stop - 1] === '\n'
      stop -= 1 if stop > start && stop < next_start && bytes[stop - 1] === '\r'
      stop
    end
  end
end
