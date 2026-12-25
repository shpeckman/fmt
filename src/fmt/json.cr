# src/fmt/json.cr

require "./json/layout"

# Formats JSON documents.
module Fmt::JSON
  # Returns *source* with uniform whitespace, and everything else kept as it is.
  #
  # Objects and arrays written on one line stay on one line if they fit in 120 columns. All others get a line for each
  # member.
  #
  # Raises `ArgumentError` if *source* is not valid UTF-8, not valid JSON, or nested more than 1000 levels deep.
  #
  # ```
  # Fmt::JSON.format(%({"size":[1,2],\n"name":"a"})) # => %({\n  "size": [1, 2],\n  "name": "a"\n}\n)
  # ```
  def self.format(source : String) : String
    raise ArgumentError.new("not valid UTF-8") unless source.valid_encoding?
    Layout.new(source).to_s
  end
end
