# spec/crystal_spec.cr

require "./spec_helper"

private def expect_crystal(source : String, expected : String, file = __FILE__, line = __LINE__) : Nil
  Fmt::Crystal.format(source).should eq(expected), file: file, line: line
  Fmt::Crystal.format(expected).should eq(expected), file: file, line: line
end

describe Fmt::Crystal do
  it "formats code" do
    expect_crystal "def add( a,b )\na+b\nend", "def add(a, b)\n  a + b\nend\n"
  end

  it "aligns hash values and comments" do
    expect_crystal "{\n\"a\" => 1, # x\n\"long\" => 2, # y\n}\n", "{\n  \"a\"    => 1, # x\n  \"long\" => 2, # y\n}\n"
  end

  it "keeps the text of strings and heredocs" do
    expect_crystal "a  =  \"x  y\"\nb = <<-E\n  x   y\n\n  E\n", "a = \"x  y\"\nb = <<-E\n  x   y\n\n  E\n"
  end

  it "formats macros" do
    expect_crystal "macro m( x )\n{{x}}  +  1\nend\n", "macro m(x)\n{{x}}  +  1\nend\n"
  end

  it "ends lines with a newline alone" do
    expect_crystal "a  = 1\r\nb = 2\r\n", "a = 1\nb = 2\n"
  end

  it "keeps an empty file" do
    expect_crystal "", ""
  end

  it "refuses code with a syntax error" do
    expect_raises(ArgumentError, /\Asyntax error at 3:1: /) { Fmt::Crystal.format("a = 1\ndef a(\n") }
  end

  it "refuses text that is not UTF-8" do
    expect_raises(ArgumentError, "not valid UTF-8") { Fmt::Crystal.format("a = \"\xff\"\n") }
  end
end
