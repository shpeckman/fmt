# src/cli.cr

require "./fmt/cli"

exit Fmt::CLI.run(ARGV, STDIN, STDOUT, STDERR)
