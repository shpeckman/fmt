# src/fmt/man.cr

require "./man/page"

# Formats man pages written with the man(7) or mdoc(7) macros.
module Fmt::Man
  # Returns *source* with tidy whitespace and without redundant paragraph
  # macros. The page renders the same.
  #
  # Text without a `.TH` or `.Dd` line is no man page and comes back as it is.
  # Raises `ArgumentError` if *source* is not valid UTF-8.
  #
  # ```
  # Fmt::Man.format(".TH CAT 1\n.SH NAME\n\n.PP\ncat  \n") # => ".TH CAT 1\n.SH NAME\ncat\n"
  # ```
  def self.format(source : String) : String
    raise ArgumentError.new("not valid UTF-8") unless source.valid_encoding?
    lines = Page.lines(source)
    return source unless macros = Page.macros(lines)
    Page.new(lines, macros).format
  end
end
