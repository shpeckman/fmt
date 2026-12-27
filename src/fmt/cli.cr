# src/fmt/cli.cr

require "option_parser"
require "../fmt"
require "./files"
require "./progress"

module Fmt
  # :nodoc:
  module CLI
    private BANNER = <<-TEXT
      Usage: fmt [options] [file | folder ...]

      Formats Markdown, reStructuredText, AsciiDoc, man page, Crystal and JSON files in place, and Rust, C, C++,
      fish, Python, Zig, Go, shell, JavaScript and TypeScript files with the formatter of the language, if it is
      installed. In a folder, formats all of these files that `.gitignore` does not hide, also in the folders below it.
      Without a file or folder, formats the current folder, or what is piped in to standard output. `-` stands for
      standard input.

      TEXT

    # Built-in formatters by file extension. Other languages are in `Tool::ALL`.
    private FORMATTERS = {
      ".md"       => ->Markdown.format(String),
      ".markdown" => ->Markdown.format(String),
      ".rst"      => ->RestructuredText.format(String),
      ".rest"     => ->RestructuredText.format(String),
      ".adoc"     => ->AsciiDoc.format(String),
      ".asciidoc" => ->AsciiDoc.format(String),
      ".man"      => ->Man.format(String),
      ".mdoc"     => ->Man.format(String),
      ".cr"       => ->Crystal.format(String),
      ".json"     => ->JSON.format(String),
    }

    # The extension of an installed man page is its section, such as `.1` or `.3p`.
    private SECTION = /\A\.[1-9][a-z0-9_]*\z/

    # The path that stands for standard input, and the file type it is taken for without `--type`.
    private STANDARD_INPUT      = "-"
    private STANDARD_INPUT_TYPE = ".md"

    # The path to format if none is given and nothing is piped in.
    private CURRENT_FOLDER = "."

    # Exit statuses. `--check` tells files to format from errors by them.
    private SUCCESS     = 0
    private UNFORMATTED = 1
    private FAILURE     = 2

    # Runs the tool with the command line *args* and returns the exit status.
    def self.run(args : Array(String), input : IO, output : IO, error : IO) : Int32
      check = help = version = false
      type = nil
      excluded = [] of String
      parser = OptionParser.new do |options|
        options.banner = BANNER
        options.on("-c", "--check", "List files that need formatting instead of writing them; exit with 1 if any") do
          check = true
        end
        options.on("-e PATTERN", "--exclude PATTERN", "Leave out the files and folders that match, written as in " \
                                                      ".gitignore; can be repeated") do |pattern|
          excluded << pattern
        end
        options.on("-t TYPE", "--type TYPE", "Format as this file type, such as rst, instead of by the extension; " \
                                             "standard input is md by default") do |name|
          type = ".#{name.lchop('.').downcase}"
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

      paths << default_path(input, type) if paths.empty?
      status = SUCCESS
      # Text typed as standard input would mix with the progress line.
      visible = Progress.supported?(error) && !paths.includes?(STANDARD_INPUT)
      files = find(paths, excluded, type)
      files.problems.each do |problem|
        error.puts "fmt: #{problem.path}: #{problem.message}"
        status = FAILURE
      end
      missing = Hash(String, Int32).new(0)
      Progress.show(error, files.found.size, visible: visible) do |progress|
        files.found.each do |file|
          path = file.path
          progress.start(path)
          if path == STANDARD_INPUT
            changed = format_input(input, output, check, type)
          else
            changed = format_file(path, check, type)
            progress.aside { output.puts path } if changed
          end
          status = Math.max(status, UNFORMATTED) if check && changed
        rescue problem : IO::Error | ArgumentError
          if problem.is_a?(Tool::Missing) && !file.named
            missing[problem.command] += 1
          else
            progress.aside { error.puts "fmt: #{file.path}: #{problem.message}" }
          end
          status = FAILURE
        end
      end
      missing.each do |command, count|
        error.puts "fmt: #{command} is not installed (#{count} #{count == 1 ? "file" : "files"})"
      end
      status
    end

    # Returns the path to format if none is given. `--type` applies to files only, so it always means standard input.
    private def self.default_path(input : IO, type : String?) : String
      type || piped?(input) ? STANDARD_INPUT : CURRENT_FOLDER
    end

    # Returns whether *input* may hold text to format. A terminal and `/dev/null` are character devices.
    private def self.piped?(input : IO) : Bool
      return true unless input.is_a?(IO::FileDescriptor)
      !input.info.type.character_device?
    rescue IO::Error
      true # Reading a closed standard input reports the error.
    end

    private def self.find(paths : Array(String), excluded : Array(String), type : String?) : Files
      files = Files.new(excluded) { |path| known?(path) }
      paths.each do |path|
        if path == STANDARD_INPUT
          files.found << Files::Found.new(path, named: true)
        elsif type && File.directory?(path)
          files.problems << Files::Problem.new(path, "--type needs a file, not a folder")
        else
          files.add(path)
        end
      end
      files
    end

    # Returns whether the file at *path* in a folder is of a known type.
    private def self.known?(path : String) : Bool
      type = File.extname(path).downcase
      return true if FORMATTERS.has_key?(type) || Tool.for(type)
      SECTION.matches?(type) && man_page?(path)
    end

    # Rotated logs and versioned libraries end in a number as well, but only man pages start with a request or a comment.
    private def self.man_page?(path : String) : Bool
      File.open(path, &.read_char).in?('.', '\'')
    rescue IO::Error | InvalidByteSequenceError
      false
    end

    # Returns whether formatting changes the text of *input*.
    private def self.format_input(input : IO, output : IO, check : Bool, type : String?) : Bool
      formatter = formatter(type || STANDARD_INPUT_TYPE, STANDARD_INPUT)
      source = input.gets_to_end
      formatted = formatter.call(source)
      changed = formatted != source
      if !check
        output.print formatted
      elsif changed
        output.puts STANDARD_INPUT
      end
      changed
    end

    # Formats the file at *path*, without writing it if *check*, and returns whether formatting changes it.
    private def self.format_file(path : String, check : Bool, type : String?) : Bool
      raise ArgumentError.new("no such file or folder") unless File.exists?(path)
      formatter = formatter(type || File.extname(path).downcase, path)
      source = File.read(path)
      formatted = formatter.call(source)
      return false if formatted == source
      File.write(path, formatted) unless check
      true
    end

    # Returns the formatter for files of *type*, with the settings that apply to a file at *path*.
    private def self.formatter(type : String, path : String) : String -> String
      type = ".man" if SECTION.matches?(type)
      if formatter = FORMATTERS[type]?
        return formatter
      end
      tool = Tool.for(type) || raise ArgumentError.new("not a file type fmt knows: #{types.join(", ")}, .1 to .9")
      # Tools tell languages apart by the extension, which `--type` replaces.
      path += type unless File.extname(path).downcase == type
      ->(source : String) { tool.format(source, path) }
    end

    private def self.types : Array(String)
      FORMATTERS.keys + Tool::ALL.flat_map(&.extensions)
    end
  end
end
