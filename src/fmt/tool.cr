# src/fmt/tool.cr

require "./tool/cargo"

# Formats source code with the formatter program of its language, which must be installed.
#
# ```
# Fmt::Tool.for(".rs").try &.format("fn  main(){}", "src/main.rs") # => "fn main() {}\n"
# ```
struct Fmt::Tool
  # The supported programs. A new language is only added here.
  ALL = [
    new("rustfmt", {".rs"}) { |path| Cargo.edition(path).try { |edition| ["--edition", edition] } || Array(String).new },
    new("clang-format", {".c", ".h", ".cc", ".cpp", ".cxx", ".hh", ".hpp", ".hxx"}) { |path| ["--assume-filename=#{path}"] },
    new("fish_indent", {".fish"}),
    new("ruff", {".py", ".pyi"}) { |path| ["format", "--quiet", "--stdin-filename", path, "-"] },
    new("zig", {".zig"}) { ["fmt", "--stdin"] },
    new("zig", {".zon"}) { ["fmt", "--stdin", "--zon"] },
  ]

  # Formatting must not change the machine: `rustup`, which runs `cargo` and `rustfmt`, would otherwise install or update
  # whatever a `rust-toolchain.toml` near the file asks for.
  private ENVIRONMENT = {"RUSTUP_AUTO_INSTALL" => "0"}

  # The name of the program.
  getter command : String

  # The file extensions of the language, such as `.rs`.
  getter extensions : Array(String)

  # Returns the tool for files with *extension*, such as `.rs`, or `nil` if there is none.
  def self.for(extension : String) : Tool?
    ALL.find &.extensions.includes?(extension)
  end

  # Creates a tool that runs *command* without arguments.
  def self.new(command : String, extensions : Enumerable(String)) : self
    new(command, extensions) { Array(String).new }
  end

  # Creates a tool that runs *command* with the arguments that the block returns for the absolute path of a file.
  #
  # The program must read source code from standard input and write it to standard output.
  def initialize(@command : String, extensions : Enumerable(String), &@arguments : String -> Array(String))
    @extensions = extensions.to_a
  end

  # Returns *source* as the program formats it.
  #
  # The program uses the settings that apply to a file at *path*, such as a `rustfmt.toml` in a folder above it. The
  # folder of *path* must exist, but the file is neither read nor written.
  #
  # Raises `ArgumentError` if the program is not installed or fails, such as on a syntax error.
  def format(source : String, path : String) : String
    return source if source.empty?
    path = File.expand_path(path)
    formatted = Tool.run(@command, @arguments.call(path), File.dirname(path), source)
    raise ArgumentError.new("#{@command} returned nothing") if formatted.empty? && !source.blank?
    formatted
  end

  # :nodoc:
  #
  # Runs *command* in *folder*, where programs look for their settings, and returns its standard output.
  def self.run(command : String, arguments : Array(String), folder : String, input : String = "") : String
    program = Process.find_executable(command) || raise ArgumentError.new("#{command} is not installed")
    output = IO::Memory.new
    error = IO::Memory.new
    process = Process.new(program, arguments, env: ENVIRONMENT, chdir: folder, input: Process::Redirect::Pipe, output: output, error: error)
    complete = feed(process.input, input)
    status = process.wait
    raise ArgumentError.new("#{command} failed: #{error.to_s.strip.presence || status}") unless status.success?
    raise ArgumentError.new("#{command} did not read the whole source") unless complete
    output.to_s
  end

  # Returns whether the program read all of *input*. One that fails early closes the pipe, but its own message says why.
  private def self.feed(pipe : IO, input : String) : Bool
    pipe << input
    pipe.close
    true
  rescue IO::Error
    false
  end
end
