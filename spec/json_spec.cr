# spec/json_spec.cr

require "./spec_helper"

# Expects *source* to be formatted as *expected*, and that to stay as it is.
private def expect_json(source : String, expected : String, file = __FILE__, line = __LINE__)
  Fmt::JSON.format(source).should eq(expected), file: file, line: line
  Fmt::JSON.format(expected).should eq(expected), file: file, line: line
end

private def expect_json_error(source : String, message : String, file = __FILE__, line = __LINE__)
  error = expect_raises(ArgumentError, file: file, line: line) { Fmt::JSON.format(source) }
  error.message.should eq("syntax error at #{message}"), file: file, line: line
end

private def nested(depth : Int32) : String
  "#{"[" * depth}#{"]" * depth}"
end

describe Fmt::JSON do
  it "gives each member of a broken object a line" do
    expect_json %({"name":"fmt",\n"size":[1,2],"empty":{ }}), <<-JSON + "\n"
      {
        "name": "fmt",
        "size": [1, 2],
        "empty": {}
      }
      JSON
  end

  it "keeps containers on one line that were written so" do
    expect_json %( { "a" :[ 1,{"b":null} ] } ), %({"a": [1, {"b": null}]}\n)
  end

  it "breaks containers around a broken one" do
    expect_json "[[1,\n2],[3]]", "[\n  [\n    1,\n    2\n  ],\n  [3]\n]\n"
  end

  it "breaks lines longer than 120 columns" do
    fits = %(["#{"é" * 116}"]\n)
    expect_json fits, %([\n  "#{"é" * 116}"\n]\n)
    fits = %(["#{"é" * 115}"]\n)
    expect_json fits, fits
  end

  it "leaves room for the key, the indentation and the comma" do
    expect_json %({\n"key":["#{"a" * 106}"],\n"b":1}), %({\n  "key": ["#{"a" * 106}"],\n  "b": 1\n}\n)
    expect_json %({\n"key":["#{"a" * 107}"],\n"b":1}), %({\n  "key": [\n    "#{"a" * 107}"\n  ],\n  "b": 1\n}\n)
  end

  it "closes empty containers on their line" do
    expect_json "[{\n\n},\n[\n]]", "[\n  {},\n  []\n]\n"
    expect_json "{\n}", "{}\n"
  end

  it "keeps one blank line between members only" do
    expect_json "[\n\n1,\n\n\n2\n\n,3\n\n]\n\n", "[\n  1,\n\n  2,\n  3\n]\n"
  end

  it "keeps numbers, escapes and duplicate keys" do
    source = %({"a": 1.0, "a": 1E+2, "b": -0, "c": 12345678901234567890.10, "d": "\\u00e9\\/\\ud800", "é": "日本"}\n)
    expect_json source, source
  end

  it "formats values without a container" do
    expect_json " 1 ", "1\n"
    expect_json "true", "true\n"
    expect_json %("a  b"), %("a  b"\n)
  end

  it "keeps the line ends of the first line and the byte order mark" do
    expect_json "\uFEFF[1,\r\n2]", "\uFEFF[\r\n  1,\r\n  2\r\n]\r\n"
    expect_json "[1,\n2]\r\n", "[\n  1,\n  2\n]\n"
  end

  it "formats up to 1000 levels of nesting" do
    result = Fmt::JSON.format(nested(1000))
    result.delete(" \n").should eq(nested(1000))
    Fmt::JSON.format(result).should eq(result)
    expect_json_error nested(1001), "1:1001: nested more than 1000 levels deep"
  end

  it "reports what was expected and where" do
    expect_json_error "", "1:1: expected a value, found the end of the file"
    expect_json_error "[1,]", "1:4: expected a value, found ']'"
    expect_json_error "[", "1:2: expected a value or ']', found the end of the file"
    expect_json_error %({"a":1,}), "1:8: expected a string as key, found '}'"
    expect_json_error "{a:1}", "1:2: expected a string as key or '}', found 'a'"
    expect_json_error %({"a" 1}), "1:6: expected ':', found '1'"
    expect_json_error "[1}", "1:3: expected ',' or the closing bracket, found '}'"
    expect_json_error "1 2", "1:3: expected the end of the file, found '2'"
    expect_json_error %({\n  "é": 1 // é\n}), "2:10: expected ',' or the closing bracket, found '/'"
    expect_json_error "[é]", "1:2: expected a value or ']', found 'é'"
    expect_json_error "\uFEFFnul", "1:1: expected a value, found 'n'"
  end

  it "reports wrong strings and numbers" do
    expect_json_error %(["a), "1:2: string without closing quote"
    expect_json_error %("a\nb"), "1:3: control character in string"
    expect_json_error %("a\\x"), "1:3: invalid escape in string"
    expect_json_error %("\\u12G4"), "1:2: invalid escape in string"
    expect_json_error "[01]", "1:3: number with leading zero"
    expect_json_error "[1.]", "1:4: expected a digit, found ']'"
    expect_json_error "-", "1:2: expected a digit, found the end of the file"
    expect_json_error "1e+", "1:4: expected a digit, found the end of the file"
  end

  it "refuses text that is not UTF-8" do
    expect_raises(ArgumentError, "not valid UTF-8") { Fmt::JSON.format(String.new(Bytes[0x22, 0xE9, 0x22])) }
  end
end
