module Fmt
  VERSION = {{ `shards version "#{__DIR__}"`.chomp.stringify }}
end