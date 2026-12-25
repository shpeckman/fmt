# src/fmt/crystal.cr

require "compiler/crystal/syntax"
require "compiler/crystal/tools/formatter"

# Formats Crystal source code.
module Fmt::Crystal
  # Returns *source* in the style of `crystal tool format`.
  #
  # Raises `ArgumentError` if *source* is not valid UTF-8 or not valid Crystal.
  #
  # ```
  # Fmt::Crystal.format("def add( a,b )\na+b\nend") # => "def add(a, b)\n  a + b\nend\n"
  # ```
  def self.format(source : String) : String
    raise ArgumentError.new("not valid UTF-8") unless source.valid_encoding?
    ::Crystal.format(source)
  rescue problem : ::Crystal::SyntaxException
    raise ArgumentError.new("syntax error at #{problem.line_number}:#{problem.column_number}: #{problem.message}")
  rescue problem : ArgumentError
    raise problem
  rescue problem
    # The formatter raises plain exceptions on code that it cannot handle.
    raise ArgumentError.new("Crystal's formatter failed: #{problem.message}")
  end
end
