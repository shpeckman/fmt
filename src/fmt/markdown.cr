# src/fmt/markdown.cr

require "./markdown/tables"

module Fmt
  # Formatting of GitHub Flavored Markdown.
  module Markdown
    # Applied in order. Each has `.format(source : String) : String`; a new formatter is only added here.
    private FORMATTERS = {Tables}

    # Returns *source* with its tables aligned and everything else unchanged.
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
