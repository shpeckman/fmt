# src/fmt/cli.cr

require "option_parser"
require "../fmt"

module Fmt
  # :nodoc:
  module CLI
    private BANNER = <<-TEXT
      Usage: fmt [options] [file ...]

      Formats Markdown files in place. Without a file, or for `-`, formats standard input to standard output.

      TEXT

    # Formatters by file extension. A new file type is only added here.
    private FORMATTERS = {
      ".md"       => ->Markdown.format(String),
      ".markdown" => ->Markdown.format(String),
    }

    # The path that stands for standard input, which is taken to be Markdown.
    private STANDARD_INPUT = "-"

    # Exit statuses. `--check` tells files to format from errors by them.
    private SUCCESS     = 0
    private UNFORMATTED = 1
    private FAILURE     = 2

    # Runs the tool with the command line *args* and returns the exit status.
    def self.run(args : Array(String), input : IO, output : IO, error : IO) : Int32
      check = help = version = false
      parser = OptionParser.new do |options|
        options.banner = BANNER
        options.on("-c", "--check", "List files that need formatting instead of writing them; exit with 1 if any") do
          check = true
        end
        options.on("--version", "Show the version") { version = true }
        options.on("-h", "--help", "Show this help") { help = true }
      end

      paths = args.dup
      begin
        parser.parse(paths)
      rescue problem : OptionParser::Exception
        error.puts "fmt: #{problem.message}"
        error.puts parser
        return FAILURE
      end
      if help
        output.puts parser
        return SUCCESS
      end
      if version
        output.puts "fmt #{VERSION}"
        return SUCCESS
      end

      paths << STANDARD_INPUT if paths.empty?
      status = SUCCESS
      paths.each do |path|
        changed = path == STANDARD_INPUT ? format_input(input, output, check) : format_file(path, output, check)
        status = Math.max(status, UNFORMATTED) if check && changed
      rescue problem : IO::Error | ArgumentError
        error.puts "fmt: #{path}: #{problem.message}"
        status = FAILURE
      end
      status
    end

    # Returns whether formatting changes the text of *input*.
    private def self.format_input(input : IO, output : IO, check : Bool) : Bool
      source = input.gets_to_end
      formatted = Markdown.format(source)
      changed = formatted != source
      if !check
        output.print formatted
      elsif changed
        output.puts STANDARD_INPUT
      end
      changed
    end

    # Formats the file at *path*, prints the path if that changes the file, and returns whether it does.
    private def self.format_file(path : String, output : IO, check : Bool) : Bool
      formatter = FORMATTERS[File.extname(path).downcase]? || raise ArgumentError.new("not a Markdown file")
      source = File.read(path)
      formatted = formatter.call(source)
      return false if formatted == source
      File.write(path, formatted) unless check
      output.puts path
      true
    end
  end
end
