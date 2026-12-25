# src/fmt.cr

require "./fmt/markdown"

# Formatters for documents.
module Fmt
  VERSION = {{ `shards version "#{__DIR__}"`.chomp.stringify }}
end
