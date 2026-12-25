# src/fmt/tool.cr

require "./tool/cargo"

# Formats source code with the formatter program of its language, which must be installed.
#
# ```
# Fmt::Tool.for(".rs").try &.format("fn  main(){}", "src/main.rs") # => "fn main() {}\n"
# ```
struct Fmt::Tool
  # Raised if the program of a tool is not installed.
  class Missing < ArgumentError
    # Returns the name of the program.
    getter command : String

    def initialize(@command : String)
      super("#{@command} is not installed")
    end
  end

  # The supported programs. A new language is only added here.
  ALL = [
    new("rustfmt", {".rs"}) { |path| Cargo.edition(path).try { |edition| ["--edition", edition] } || Array(String).new },
    new("clang-format", {".c", ".h", ".cc", ".cpp", ".cxx", ".hh", ".hpp", ".hxx"}) { |path| ["--assume-filename=#{path}"] },
    new("fish_indent", {".fish"}),
    new("ruff", {".py", ".pyi"}) { |path| ["format", "--quiet", "--stdin-filename", path, "-"] },
    new("zig", {".zig"}) { ["fmt", "--stdin"] },
    new("zig", {".zon"}) { ["fmt", "--stdin", "--zon"] },
    new("gofmt", {".go"}),
    new("shfmt", {".sh", ".bash", ".zsh", ".ksh", ".bats"}) { |path| ["--filename", path] },
    # It reads its ignore files only from the folder it runs in, and replaces bytes that are not UTF-8.
    new("prettier", {".js", ".jsx", ".mjs", ".cjs", ".ts", ".tsx", ".mts", ".cts"},
      root: {".prettierignore", "package.json"}, programs: "node_modules/.bin", utf8: true) { |path| ["--stdin-filepath", path] },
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
  # The program must read source code from standard input and write it to standard output. It runs in the folder of the
  # file, or in the nearest one above that has the first file of *root* found in any. A copy of the program in *programs*,
  # such as `node_modules/.bin`, in a folder above the file is preferred to the one in `PATH`. With *utf8*, source code
  # that is not valid UTF-8 is refused.
  def initialize(@command : String, extensions : Enumerable(String), *, root : Enumerable(String) = [] of String,
                 @programs : String? = nil, @utf8 : Bool = false, &@arguments : String -> Array(String))
    @extensions = extensions.to_a
    @root = root.to_a
  end

  # Returns *source* as the program formats it.
  #
  # The program uses the settings that apply to a file at *path*, such as a `rustfmt.toml` in a folder above it. The
  # folder of *path* must exist, but the file is neither read nor written.
  #
  # Raises `Missing` if the program is not installed, and `ArgumentError` if it refuses the encoding or fails, such as on
  # a syntax error.
  def format(source : String, path : String) : String
    return source if source.empty?
    raise ArgumentError.new("not valid UTF-8") if @utf8 && !source.valid_encoding?
    path = File.expand_path(path)
    formatted = Tool.run(@command, @arguments.call(path), folder(path), source, program(path))
    raise ArgumentError.new("#{@command} returned nothing") if formatted.empty? && !source.blank?
    formatted
  end

  private def folder(path : String) : String
    @root.each do |name|
      marker = Tool.above(path, name)
      return File.dirname(marker) if marker
    end
    File.dirname(path)
  end

  private def program(path : String) : String?
    local = @programs.try { |programs| Tool.above(path, File.join(programs, @command)) }
    local.try { |file| Process.find_executable(file) } || Process.find_executable(@command)
  end

  # :nodoc:
  #
  # Returns the path of the file *name* in the nearest folder above the absolute *path* that has it.
  def self.above(path : String, name : String) : String?
    Path[path].parents.reverse_each.map { |folder| (folder / name).to_s }.find { |file| File.file?(file) }
  end

  # :nodoc:
  #
  # Runs *program*, known to the user as *command*, in *folder*, and returns its standard output.
  def self.run(command : String, arguments : Array(String), folder : String, input : String = "",
               program : String? = Process.find_executable(command)) : String
    raise Missing.new(command) unless program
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
