# spec/files_spec.cr

require "file_utils"
require "./spec_helper"
require "../src/fmt/files"

# Makes *files*, path to text, in a new folder and changes into it. Neither the
# settings of the user nor a repository around the folder count.
private def tree(files : Hash(String, String), & : ->) : Nil
  folder = File.join(Dir.tempdir, "fmt-spec-#{Random.new.hex(6)}")
  before = {"GIT_CONFIG_GLOBAL", "GIT_CONFIG_NOSYSTEM", "XDG_CONFIG_HOME"}.to_h { |name| {name, ENV[name]?} }
  ENV["GIT_CONFIG_GLOBAL"] = "/dev/null"
  ENV["GIT_CONFIG_NOSYSTEM"] = "1"
  ENV["XDG_CONFIG_HOME"] = File.join(folder, "config")
  files.each do |path, text|
    path = File.join(folder, "project", path)
    Dir.mkdir_p(File.dirname(path))
    File.write(path, text)
  end
  Dir.cd(File.join(folder, "project")) { yield }
ensure
  before.try &.each { |name, value| ENV[name] = value }
  FileUtils.rm_rf(folder) if folder
end

private def find(*targets : String, except : Array(String) = [] of String) : Array(String)
  files = Fmt::Files.new(except) { |path| path.ends_with?(".md") }
  targets.each { |target| files.add(target) }
  files.problems.should be_empty
  files.found.map(&.path)
end

private REPOSITORY = {".git/HEAD" => ""}

describe Fmt::Files do
  it "finds known files in all folders, sorted" do
    tree({"b.md" => "", "a/z.md" => "", "a/b/c.md" => "", "a/x.txt" => "", ".github/r.md" => ""}) do
      find(".").should eq [".github/r.md", "a/b/c.md", "a/z.md", "b.md"]
      find("a").should eq ["a/b/c.md", "a/z.md"]
      find("./a/").should eq ["a/b/c.md", "a/z.md"]
      find("a/b/..").should eq ["a/b/../b/c.md", "a/b/../z.md"]
      Dir.cd("a") { find("..").should contain "../b.md" }
    end
  end

  it "keeps named files of any type and lists every file once" do
    tree({"a.md" => "", "b.txt" => ""}) do
      find("b.txt", "a.md", ".", "./a.md", "none").should eq ["b.txt", "a.md", "none"]
    end
  end

  it "skips repositories, dependencies and links" do
    files = {".git/a.md" => "", "node_modules/a.md" => "", "lib/a.md" => "", "x/lib/a.md" => "", "shard.yml" => ""}
    tree(files) do
      File.symlink("x", "link")
      File.symlink("x/lib/a.md", "link.md")
      find(".").should eq ["x/lib/a.md"]
      find("link", "node_modules", "lib").should eq ["link/lib/a.md", "node_modules/a.md", "lib/a.md"]
    end
  end

  it "respects ignore files in every folder" do
    files = {
      ".gitignore"        => "/dist/\n*.tmp.md\n",
      ".git/info/exclude" => "secret.md\n",
      "a.tmp.md"          => "",
      "dist/a.md"         => "",
      "docs/.gitignore"   => "!keep.tmp.md\nold\n",
      "docs/dist/a.md"    => "",
      "docs/keep.tmp.md"  => "",
      "docs/old/a.md"     => "",
      "docs/secret.md"    => "",
    }
    tree(REPOSITORY.merge(files)) do
      find(".").should eq ["docs/dist/a.md", "docs/keep.tmp.md"]
      Dir.cd("docs") { find(".").should eq ["dist/a.md", "keep.tmp.md"] }
    end
  end

  it "respects the ignore file of the user" do
    tree(REPOSITORY.merge({"a.md" => "", "b.md" => ""})) do
      Dir.mkdir_p("../config/git")
      File.write("../config/git/ignore", "a.md\n")
      find(".").should eq ["b.md"]
    end
  end

  it "starts afresh in a repository inside another" do
    tree(REPOSITORY.merge({".gitignore" => "a.md\n", "sub/.git/HEAD" => "", "sub/a.md" => ""})) do
      find(".").should eq ["sub/a.md"]
    end
  end

  it "follows the link to the repository of a worktree" do
    files = {".git" => "gitdir: ../main/w\n", "../main/w/commondir" => "..\n", "../main/info/exclude" => "a.md\n",
             "a.md" => "", "b.md" => ""}
    tree(files) { find(".").should eq ["b.md"] }
  end

  it "prefers named targets to ignore files" do
    files = {
      ".gitignore"      => "dist/\ncache/*\n*.log.md\n",
      "dist/a.md"       => "",
      "dist/x/b.md"     => "",
      "dist/x/c.log.md" => "",
      "cache/a.md"      => "",
      "own/.gitignore"  => "*\n",
      "own/a.md"        => "",
    }
    tree(REPOSITORY.merge(files)) do
      find(".").should be_empty
      find("dist/x/c.log.md").should eq ["dist/x/c.log.md"]
      find("dist").should eq ["dist/a.md", "dist/x/b.md"]
      find("dist/x").should eq ["dist/x/b.md"]
      find("cache", "own").should eq ["cache/a.md", "own/a.md"]
      Dir.cd("dist") { find(".").should eq ["a.md", "x/b.md"] }
    end
  end

  it "keeps rules that pick files" do
    files = {".gitignore" => "*\n!*/\n!a.md\n", "a.md" => "", "b.md" => "", "x/a.md" => "", "x/b.md" => ""}
    tree(REPOSITORY.merge(files)) do
      find(".").should eq ["a.md", "x/a.md"]
      find("x").should eq ["x/a.md"]
    end
  end

  it "leaves out what is excluded, even if named" do
    tree({"a.md" => "", "b/a.md" => "", "b/c.md" => "", "d/b/e.md" => ""}) do
      find(".", except: ["b/"]).should eq ["a.md"]
      find(".", except: ["/b", "./a.md"]).should eq ["d/b/e.md"]
      find(".", except: ["a.md", "!/b/a.md"]).should eq ["b/a.md", "b/c.md", "d/b/e.md"]
      find("a.md", "b", "b/c.md", except: ["a.md", "b"]).should be_empty
      Dir.cd("d") { find("..", except: ["../b", "b"]).should eq ["../a.md"] }
    end
  end

  it "reports folders it cannot read and goes on" do
    tree({"a/a.md" => "", "b.md" => ""}) do
      File.chmod("a", 0o000)
      files = Fmt::Files.new([] of String) { true }
      files.add(".")
      File.chmod("a", 0o700)
      files.found.map(&.path).should eq ["b.md"]
      files.problems.map(&.path).should eq ["a"]
    end
  end
end
