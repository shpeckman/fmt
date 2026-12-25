# src/fmt/markdown.cr

require "./markdown/blank_lines"
require "./markdown/lists"
require "./markdown/tables"
require "./markdown/whitespace"

module Fmt
  # Formatting of GitHub Flavored Markdown.
  module Markdown
    # Applied in order. Each has `.format(source : String) : String`; a new formatter is only added here.
    private FORMATTERS = {Whitespace, BlankLines, Lists, Tables}

    # Returns *source* in a uniform layout that renders the same: aligned tables, `-` for bullets, numbered items
    # counted up, one blank line between blocks, no trailing whitespace and one newline at the end. Code, HTML and front
    # matter stay as they are.
    #
    # Raises `ArgumentError` if *source* is not valid UTF-8.
    #
    # ```
    # Fmt::Markdown.format("| a | b |\n| --- | --: |\n| long | 1 |\n")
    # # => "| a    | b |\n|------|--:|\n| long | 1 |\n"
    # ```
    def self.format(source : String) : String
      raise ArgumentError.new("not valid UTF-8") unless source.valid_encoding?
      FORMATTERS.each { |formatter| source = formatter.format(source) }
      source
    end
  end
end
