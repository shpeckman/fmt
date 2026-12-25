# src/fmt/restructured_text.cr

require "./layout"
require "./restructured_text/rules"

module Fmt
  # Formatting of reStructuredText.
  module RestructuredText
    # Returns *source* in a uniform layout that renders the same: heading lines as long as their titles, one blank line
    # between blocks and around headings, no trailing whitespace and one newline at the end. The inside of lists,
    # quotes, tables and directives keeps its layout.
    #
    # Raises `ArgumentError` if *source* is not valid UTF-8.
    #
    # ```
    # Fmt::RestructuredText.format("Title\n========\nText\n")
    # # => "Title\n=====\n\nText\n"
    # ```
    def self.format(source : String) : String
      raise ArgumentError.new("not valid UTF-8") unless source.valid_encoding?
      Layout.format(source, Rules)
    end
  end
end
