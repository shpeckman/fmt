# spec/cli_spec.cr

require "file_utils"
require "./spec_helper"
require "../src/fmt/cli"

private TABLE   = "| a | b |\n|-|-|\n| long | c |\n"
private ALIGNED = "| a    | b |\n|------|---|\n| long | c |\n"

private def cli(args : Array(String), input : String = "") : {Int32, String, String}
  cli(args, IO::Memory.new(input))
end

private def cli(args : Array(String), input : IO) : {Int32, String, String}
  output = IO::Memory.new
  error = IO::Memory.new
  status = Fmt::CLI.run(args, input, output, error)
  {status, output.to_s, error.to_s}
end

# Writes *text* to a temporary file called *name* and yields its path.
private def with_file(name : String, text : String, & : String ->) : Nil
  root = File.join(Dir.tempdir, "fmt-spec-#{Random.new.hex(6)}")
  Dir.mkdir_p(root)
  path = File.join(root, name)
  File.write(path, text)
  begin
    yield path
  ensure
    FileUtils.rm_rf(root)
  end
end

describe Fmt::CLI do
  it "formats files in place and lists them" do
    with_file("a.md", TABLE) do |path|
      cli([path]).should eq({0, "#{path}\n", ""})
      File.read(path).should eq ALIGNED
    end
  end

  it "does not write files that are formatted" do
    with_file("a.md", ALIGNED) do |path|
      time = Time.utc(2020, 1, 1)
      File.utime(time, time, path)
      cli([path]).should eq({0, "", ""})
      File.info(path).modification_time.should eq time
    end
  end

  it "formats standard input to standard output" do
    cli(Array(String).new, TABLE).should eq({0, ALIGNED, ""})
    cli(["-"], ALIGNED).should eq({0, ALIGNED, ""})
  end

  it "only lists files with --check" do
    with_file("a.MD", TABLE) do |path|
      cli(["--check", path]).should eq({1, "#{path}\n", ""})
      File.read(path).should eq TABLE
    end
    cli(["--check"], TABLE).should eq({1, "-\n", ""})
    cli(["--check"], ALIGNED).should eq({0, "", ""})
  end

  it "refuses other files and goes on with the next" do
    with_file("a.txt", TABLE) do |other|
      with_file("a.md", TABLE) do |path|
        cli([other, path]).should eq({2, "#{path}\n", "fmt: #{other}: not a file type fmt knows: .md, .markdown, .rst, .rest, .adoc, .asciidoc, .man, .mdoc, .cr, .json, .rs, .c, .h, .cc, .cpp, .cxx, .hh, .hpp, .hxx, .fish, .py, .pyi, .zig, .zon, .go, .sh, .bash, .zsh, .ksh, .bats, .js, .jsx, .mjs, .cjs, .ts, .tsx, .mts, .cts, .1 to .9\n"})
        File.read(other).should eq TABLE
        File.read(path).should eq ALIGNED
      end
    end
  end

  it "formats reStructuredText files" do
    with_file("a.rst", "Title\n=====\n\n\nText") do |path|
      cli([path]).should eq({0, "#{path}\n", ""})
      File.read(path).should eq "Title\n=====\n\nText\n"
    end
  end

  it "formats AsciiDoc files" do
    {"a.adoc", "a.asciidoc"}.each do |name|
      with_file(name, "== Title\nText\n\n\nMore") do |path|
        cli([path]).should eq({0, "#{path}\n", ""})
        File.read(path).should eq "== Title\n\nText\n\nMore\n"
      end
    end
  end

  it "formats man pages" do
    {"a.1", "a.3p", "a.man", "a.mdoc"}.each do |name|
      with_file(name, ".TH A 1\n.SH NAME\n\n.PP\na  ") do |path|
        cli([path]).should eq({0, "#{path}\n", ""})
        File.read(path).should eq ".TH A 1\n.SH NAME\na\n"
      end
    end
  end

  it "formats Crystal files" do
    with_file("a.cr", "a  =  1") do |path|
      cli([path]).should eq({0, "#{path}\n", ""})
      File.read(path).should eq "a = 1\n"
    end
  end

  it "keeps a file with a syntax error" do
    with_file("a.cr", "def  a(") do |path|
      status, output, error = cli([path])
      {status, output}.should eq({2, ""})
      error.should start_with "fmt: #{path}: syntax error at 1:"
      File.read(path).should eq "def  a("
    end
  end

  it "formats files with the tool of their language" do
    pending!("needs clang-format") unless Process.find_executable("clang-format")
    with_file("a.C", "int  a;\n") do |path|
      cli(["--check", path]).should eq({1, "#{path}\n", ""})
      cli([path]).should eq({0, "#{path}\n", ""})
      File.read(path).should eq "int a;\n"
    end
    cli(["--type", "c"], "int  a;\n").should eq({0, "int a;\n", ""})
    with_file("a.txt", "int  a;\n") do |path|
      cli(["--type", "c", path]).should eq({0, "#{path}\n", ""})
      File.read(path).should eq "int a;\n"
    end
  end

  it "keeps a file whose tool is not installed" do
    with_file("a.fish", "echo  a") do |path|
      search = ENV["PATH"]?
      begin
        ENV["PATH"] = "/nonexistent"
        cli([path]).should eq({2, "", "fmt: #{path}: fish_indent is not installed\n"})
      ensure
        ENV["PATH"] = search
      end
      File.read(path).should eq "echo  a"
    end
  end

  it "formats as the type given with --type" do
    cli(["--type", "rst"], "Title\n=======\n").should eq({0, "Title\n=====\n", ""})
    with_file("a.txt", "Title\n=======\n") do |path|
      cli(["-t", ".RST", path]).should eq({0, "#{path}\n", ""})
      File.read(path).should eq "Title\n=====\n"
    end
    status, _, error = cli(["-t", "txt"], TABLE)
    status.should eq 2
    error.should start_with "fmt: -: not a file type fmt knows"
  end

  it "reports paths that do not exist" do
    cli(["/nonexistent/a.md"]).should eq({2, "", "fmt: /nonexistent/a.md: no such file or folder\n"})
    cli(["/nonexistent"]).should eq({2, "", "fmt: /nonexistent: no such file or folder\n"})
  end

  it "reports files it cannot read" do
    with_file("a.md", TABLE) do |path|
      File.chmod(path, 0o000)
      status, output, error = cli(["--check", path])
      status.should eq 2
      output.should be_empty
      error.should start_with "fmt: #{path}: "
      error.should contain "Permission denied"
    end
  end

  it "reports wrong flags" do
    status, output, error = cli(["--wrong"])
    status.should eq 2
    output.should be_empty
    error.should contain "Usage: fmt"
  end

  it "shows the version and the help" do
    cli(["--version"]).should eq({0, "fmt #{Fmt::VERSION}\n", ""})
    status, output, _ = cli(["--help"])
    status.should eq 0
    output.should contain "--check"
  end

  it "formats the files in a folder" do
    with_file("a.md", TABLE) do |path|
      folder = File.dirname(path)
      File.write(File.join(folder, "notes.txt"), "x")
      File.write(File.join(folder, "app.log.1"), "x  \n")
      File.write(File.join(folder, "page.1"), ".TH A 1  \n")
      page = File.join(folder, "page.1")
      cli(["--check", folder]).should eq({1, "#{path}\n#{page}\n", ""})
      cli(["--check", "--exclude", "*.1", folder]).should eq({1, "#{path}\n", ""})
      cli([folder]).should eq({0, "#{path}\n#{page}\n", ""})
      File.read(path).should eq ALIGNED
      cli([folder]).should eq({0, "", ""})
    end
  end

  it "formats the current folder without arguments if nothing is piped in" do
    with_file("a.md", TABLE) do |path|
      folder = File.dirname(path)
      Dir.mkdir(File.join(folder, ".git"))
      Dir.mkdir(File.join(folder, "sub"))
      File.write(File.join(folder, ".gitignore"), "hidden.md\n")
      File.write(File.join(folder, "hidden.md"), TABLE)
      File.write(File.join(folder, "sub", "b.md"), TABLE)
      File.open(File::NULL) do |input|
        Dir.cd(folder) do
          cli(["--check"], input).should eq({1, "a.md\nsub/b.md\n", ""})
          cli(["--exclude", "sub"], input).should eq({0, "a.md\n", ""})
          cli(Array(String).new, input).should eq({0, "sub/b.md\n", ""})
          cli(Array(String).new, input).should eq({0, "", ""})
        end
      end
      File.read(path).should eq ALIGNED
      File.read(File.join(folder, "hidden.md")).should eq TABLE
    end
  end

  it "formats a redirected file or pipe instead of the current folder" do
    with_file("a.md", TABLE) do |path|
      Dir.cd(File.dirname(path)) do
        File.open(path) { |input| cli(Array(String).new, input).should eq({0, ALIGNED, ""}) }
        IO.pipe do |reader, writer|
          writer.print TABLE
          writer.close
          cli(Array(String).new, reader).should eq({0, ALIGNED, ""})
        end
      end
      File.read(path).should eq TABLE
    end
  end

  it "reads standard input for - and --type even if nothing is piped in" do
    with_file("a.md", TABLE) do |path|
      File.open(File::NULL) do |input|
        Dir.cd(File.dirname(path)) do
          cli(["-"], input).should eq({0, "", ""})
          cli(["--type", "md"], input).should eq({0, "", ""})
        end
      end
      File.read(path).should eq TABLE
    end
  end

  it "reports a missing tool once for a folder" do
    with_file("a.fish", "echo a") do |path|
      folder = File.dirname(path)
      File.write(File.join(folder, "b.fish"), "echo b")
      before = ENV["PATH"]?
      ENV["PATH"] = "/nonexistent"
      begin
        cli([folder]).should eq({2, "", "fmt: fish_indent is not installed (2 files)\n"})
      ensure
        ENV["PATH"] = before
      end
    end
  end

  it "refuses a type for a folder" do
    with_file("a.md", TABLE) do |path|
      folder = File.dirname(path)
      cli(["--type", "md", folder]).should eq({2, "", "fmt: #{folder}: --type needs a file, not a folder\n"})
      File.read(path).should eq TABLE
    end
  end
end
