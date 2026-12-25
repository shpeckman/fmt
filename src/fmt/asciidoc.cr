# src/fmt/asciidoc.cr

require "./asciidoc/rules"
require "./layout"

module Fmt
  # Formatting of AsciiDoc.
  module AsciiDoc
    # Returns *source* in a uniform layout that renders the same: one blank line between blocks and around section
    # titles, no trailing whitespace and one newline at the end. The document header and the inside of lists, tables and
    # delimited blocks keep their layout.
    #
    # Raises `ArgumentError` if *source* is not valid UTF-8.
    #
    # ```
    # Fmt::AsciiDoc.format("== Title\nText\n\n\nMore\n")
    # # => "== Title\n\nText\n\nMore\n"
    # ```
    def self.format(source : String) : String
      raise ArgumentError.new("not valid UTF-8") unless source.valid_encoding?
      Layout.format(source, Rules)
    end
  end
end
