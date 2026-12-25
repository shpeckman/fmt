# spec/tool_spec.cr

require "file_utils"
require "./spec_helper"

# Creates a folder with *files*, texts by relative path, and yields its path.
private def with_folder(files : Hash(String, String), & : String ->) : Nil
  root = File.join(Dir.tempdir, "fmt-spec-#{Random.new.hex(6)}")
  begin
    files.each do |name, text|
      path = File.join(root, name)
      Dir.mkdir_p(File.dirname(path))
      File.write(path, text)
    end
    yield root
  ensure
    FileUtils.rm_rf(root)
  end
end

# Formats *source* as the file *name* in a folder with *files*.
private def format(name : String, source : String, files = Hash(String, String).new) : String
  with_folder(files.merge({name => source})) do |root|
    path = File.join(root, name)
    tool = Fmt::Tool.for(File.extname(name)) || fail "no tool for #{name}"
    formatted = tool.format(source, path)
    File.read(path).should eq source
    return formatted
  end
  source
end

# Defines an example that needs *commands*, and is pending where one is not installed.
private def it_with(commands : Enumerable(String), description : String, file = __FILE__, line = __LINE__, &block : ->) : Nil
  if commands.all? { |command| Process.find_executable(command) }
    it(description, file, line, &block)
  else
    pending("#{description} (needs #{commands.join(", ")})", file, line)
  end
end

private def shell(script : String) : Fmt::Tool
  Fmt::Tool.new("sh", {".x"}) { |path| ["-c", script, path] }
end

describe Fmt::Tool do
  it "finds tools by extension" do
    Fmt::Tool.for(".hpp").try(&.command).should eq "clang-format"
    Fmt::Tool.for(".md").should be_nil
  end

  it "has one tool per extension" do
    extensions = Fmt::Tool::ALL.flat_map(&.extensions)
    extensions.uniq.should eq extensions
  end

  it "passes the source and the absolute path, and runs in the folder of the file" do
    folder = File.realpath(Dir.tempdir)
    shell("cat; pwd; echo $0").format("a\n", File.join(folder, "b.x")).should eq "a\n#{folder}\n#{folder}/b.x\n"
  end

  it "keeps an empty source" do
    shell("echo a").format("", "a.x").should eq ""
  end

  it "passes sources larger than a pipe" do
    source = "line\n" * 200_000
    shell("cat").format(source, "a.x").should eq source
  end

  it "raises if the program is not installed" do
    expect_raises(ArgumentError, "fmt-no-such-tool is not installed") do
      Fmt::Tool.new("fmt-no-such-tool", {".x"}).format("a", "a.x")
    end
  end

  it "raises if the program fails" do
    expect_raises(ArgumentError, "sh failed: wrong") { shell("echo a; echo wrong >&2; exit 3").format("a", "a.x") }
    expect_raises(ArgumentError, "sh failed: ") { shell("exit 3").format("line\n" * 200_000, "a.x") }
  end

  it "raises if the program does not read the whole source" do
    expect_raises(ArgumentError, "sh did not read the whole source") do
      shell("echo a").format("line\n" * 200_000, "a.x")
    end
  end

  it "keeps rustup from installing toolchains" do
    shell("cat; echo $RUSTUP_AUTO_INSTALL").format("a\n", "a.x").should eq "a\n0\n"
  end

  it "raises if the program returns nothing" do
    expect_raises(ArgumentError, "sh returned nothing") { shell("cat >/dev/null").format("a", "a.x") }
  end

  it_with({"rustfmt"}, "formats Rust") do
    format("a.rs", "fn  main(){}").should eq "fn main() {}\n"
    format("a.rs", "fn  main(){if true{}}", {"rustfmt.toml" => "hard_tabs = true\n"}).should eq "fn main() {\n\tif true {}\n}\n"
    expect_raises(ArgumentError, "rustfmt failed: error: ") { format("a.rs", "fn main( {") }
  end

  it_with({"rustfmt", "cargo"}, "formats Rust in the edition of its package") do
    source = "async fn  a(){}\n"
    formatted = "async fn a() {}\n"
    files = {"Cargo.toml" => "[package]\nname = \"a\"\nedition = \"2021\"\n", "src/lib.rs" => ""}
    format("src/b.rs", source, files).should eq formatted

    workspace = {
      "Cargo.toml"   => "[workspace]\nmembers = [\"a\"]\nresolver = \"2\"\n[workspace.package]\nedition = \"2021\"\n",
      "a/Cargo.toml" => "[package]\nname = \"a\"\nedition.workspace = true\n",
      "a/src/lib.rs" => "",
    }
    format("a/src/b.rs", source, workspace).should eq formatted
    format("b.rs", "fn  b(){}\n", workspace).should eq "fn b() {}\n"
    expect_raises(ArgumentError, "cargo failed: ") { format("b.rs", source, {"Cargo.toml" => "[wrong"}) }
  end

  it_with({"clang-format"}, "formats C and C++") do
    format("a.c", "int  a;\n").should eq "int a;\n"
    format("a.cpp", "class A{int  a;};", {".clang-format" => "IndentWidth: 7\n"}).should eq "class A {\n       int a;\n};"
    format("a.h", "int  a;\n", {".clang-format-ignore" => "a.h\n"}).should eq "int  a;\n"
  end

  it_with({"fish_indent"}, "formats fish") do
    format("a.fish", "if true\necho  a\nend").should eq "if true\n    echo a\nend\n"
  end

  it_with({"ruff"}, "formats Python") do
    format("a.py", "a  = 'b'\n").should eq "a = \"b\"\n"
    format("a.py", "a  = 'b'\n", {"ruff.toml" => "[format]\nquote-style = \"single\"\n"}).should eq "a = 'b'\n"
    expect_raises(ArgumentError, "ruff failed: ") { format("a.py", "def a(\n") }
  end

  it_with({"zig"}, "formats Zig") do
    format("a.zig", "const  a=1;").should eq "const a = 1;\n"
    format("a.zon", ".{ .a=1 }").should eq ".{ .a = 1 }\n"
    expect_raises(ArgumentError, "zig failed: ") { format("a.zig", "const a=;") }
  end

  it_with({"gofmt"}, "formats Go") do
    format("a.go", "package a\nfunc  f(){\nx:=1\n}").should eq "package a\n\nfunc f() {\n\tx := 1\n}\n"
    expect_raises(ArgumentError, "gofmt failed: ") { format("a.go", "package a\nfunc {\n") }
  end

  it_with({"shfmt"}, "formats shell scripts") do
    source = "if true;then\necho  a\nfi"
    format("a.sh", source).should eq "if true; then\n\techo a\nfi\n"
    format("b/a.sh", source, {".editorconfig" => "root = true\n[*.sh]\nindent_style = space\nindent_size = 3\n"})
      .should eq "if true; then\n   echo a\nfi\n"
    format("a.bash", "a=( 1  2 )\n").should eq "a=(1 2)\n"
    format("a.zsh", "echo  ${(f)a}\n").should eq "echo ${(f)a}\n"
    expect_raises(ArgumentError, "shfmt failed: ") { format("a.sh", "if true\n") }
  end

  it_with({"prettier"}, "formats JavaScript and TypeScript") do
    format("a.js", "const a  = 'b'").should eq "const a = \"b\";\n"
    format("a.jsx", "const a=<b   c='d'/>").should eq "const a = <b c=\"d\" />;\n"
    format("a.ts", "let a:number=1").should eq "let a: number = 1;\n"
    format("a.tsx", "let a:B=<b/>").should eq "let a: B = <b />;\n"
    format("b/a.js", "a('b')", {".prettierrc" => %({"singleQuote":true,"semi":false})}).should eq "a('b')\n"
    expect_raises(ArgumentError, "prettier failed: ") { format("a.ts", "let = = 1") }
  end

  it_with({"prettier"}, "applies a .prettierignore in a folder above the file") do
    format("b/c/a.js", "a  ( )", {".prettierignore" => "b/c\n", "b/package.json" => "{}"}).should eq "a  ( )"
  end

  it "prefers the prettier of the project" do
    with_folder({"a/node_modules/.bin/prettier" => "#!/bin/sh\ncat\npwd\n", "a/package.json" => "{}", "a/b/a.ts" => ""}) do |root|
      File.chmod(File.join(root, "a/node_modules/.bin/prettier"), 0o755)
      tool = Fmt::Tool.for(".ts") || fail "no tool"
      tool.format("a\n", File.join(root, "a/b/a.ts")).should eq "a\n#{File.realpath(File.join(root, "a"))}\n"
    end
  end

  it "refuses JavaScript that is not valid UTF-8" do
    expect_raises(ArgumentError, "not valid UTF-8") { format("a.js", "a('\xE9')\n") }
  end
end
