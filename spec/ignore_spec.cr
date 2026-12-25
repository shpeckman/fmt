# spec/ignore_spec.cr

require "./spec_helper"
require "../src/fmt/ignore"

private def ignored?(rules : String, path : String, folder : Bool = false) : Bool?
  Fmt::Ignore.parse(rules).ignored?(path, folder)
end

describe Fmt::Ignore do
  it "matches names at any depth" do
    ignored?("*.log", "a.log").should be_true
    ignored?("*.log", "x/y/a.log").should be_true
    ignored?("*.log", "a.logs").should be_nil
    ignored?("a?c", "x/abc").should be_true
    ignored?("a?c", "a/c").should be_nil
  end

  it "anchors patterns with a slash" do
    ignored?("/a", "a").should be_true
    ignored?("/a", "x/a").should be_nil
    ignored?("x/a", "x/a").should be_true
    ignored?("x/a", "y/x/a").should be_nil
    ignored?("x/*", "x/a/b").should be_nil
  end

  it "matches any depth for two stars" do
    ignored?("**/a", "a").should be_true
    ignored?("**/a", "x/y/a").should be_true
    ignored?("x/**", "x/y/a").should be_true
    ignored?("x/**", "x").should be_nil
    ignored?("x/**/a", "x/a").should be_true
    ignored?("x/**/a", "x/y/z/a").should be_true
    ignored?("x/a**", "x/ab/c").should be_nil
  end

  it "limits patterns that end in a slash to folders" do
    ignored?("a/", "x/a", folder: true).should be_true
    ignored?("a/", "x/a").should be_nil
  end

  it "takes the last rule that matches" do
    rules = "*.md\n!a.md\n"
    ignored?(rules, "b.md").should be_true
    ignored?(rules, "a.md").should be_false
  end

  it "skips comments and empty lines" do
    ignored?("# a\n\n  \n/\n", "a").should be_nil
    ignored?("\\#a", "#a").should be_true
    ignored?("\\!a", "!a").should be_true
  end

  it "drops spaces at the end unless escaped" do
    ignored?("a  ", "a").should be_true
    ignored?("a\\  ", "a ").should be_true
    ignored?("a b\r\n", "a b").should be_true
  end

  it "matches sets" do
    ignored?("[a-c].x", "b.x").should be_true
    ignored?("[!a-c].x", "b.x").should be_nil
    ignored?("[^a-c].x", "d.x").should be_true
    ignored?("[]x]", "]").should be_true
    ignored?("[a-]", "-").should be_true
    ignored?("[\\]]", "]").should be_true
    ignored?("[[:digit:]_]", "7").should be_true
    ignored?("[z-a]", "b").should be_nil
    ignored?("x[/]a", "x/a").should be_nil
  end

  it "ignores malformed patterns" do
    ignored?("[a", "[a").should be_nil
    ignored?("a\\", "a\\").should be_nil
    ignored?("[[:none:]]", "n").should be_nil
  end

  it "takes special characters of regular expressions literally" do
    ignored?("a.b+(c)$", "a.b+(c)$").should be_true
    ignored?("a.b", "axb").should be_nil
  end

  it "applies only below its folder" do
    ignore = Fmt::Ignore.parse("/a", "/x/y")
    ignore.ignored?("/x/y/a", false).should be_true
    ignore.ignored?("/x/yy/a", false).should be_nil
    ignore.ignored?("/a", false).should be_nil
  end

  it "compares bytes like git" do
    ignored?("?", "é").should be_nil
    ignored?("??", "é").should be_true
    ignored?("é", "é").should be_true
    ignored?("[!a]", "é").should be_nil
  end

  it "matches the first character of a reversed range" do
    ignored?("[z-a]", "z").should be_true
    ignored?("[z-a]", "a").should be_nil
  end

  it "accepts names that are not valid UTF-8" do
    ignored?("*.md", "\xFF.md").should be_true
  end
end
