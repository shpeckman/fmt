# src/fmt/text.cr

module Fmt
  # :nodoc:
  # What the text of documents has in common, whatever their format.
  module Text
    BYTE_ORDER_MARK = "\uFEFF"

    # Returns the line ending of the document, by its first line.
    def self.newline(bytes : Bytes) : String
      index = bytes.index('\n'.ord.to_u8)
      index && index > 0 && bytes[index - 1] === '\r' ? "\r\n" : "\n"
    end
  end
end
