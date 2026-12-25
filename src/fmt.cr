# src/fmt.cr

require "./fmt/asciidoc"
require "./fmt/man"
require "./fmt/markdown"
require "./fmt/restructured_text"

# Formatters for documents.
module Fmt
  VERSION = {{ `shards version "#{__DIR__}"`.chomp.stringify }}
end
