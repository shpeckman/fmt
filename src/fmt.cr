# src/fmt.cr

require "./fmt/asciidoc"
require "./fmt/crystal"
require "./fmt/json"
require "./fmt/man"
require "./fmt/markdown"
require "./fmt/restructured_text"
require "./fmt/tool"

# Formatters for documents and source code.
module Fmt
  VERSION = {{ `shards version "#{__DIR__}"`.chomp.stringify }}
end
