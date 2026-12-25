# spec/spec_helper.cr

require "spec"
require "../src/fmt"

# Expects *source* to be formatted as *expected*, and *expected* to stay as it is.
def expect_format(source : String, expected : String, file = __FILE__, line = __LINE__) : Nil
  Fmt::Markdown.format(source).should eq(expected), file: file, line: line
  Fmt::Markdown.format(expected).should eq(expected), file: file, line: line
end

# Expects *source* to stay as it is.
def expect_unchanged(source : String, file = __FILE__, line = __LINE__) : Nil
  Fmt::Markdown.format(source).should eq(source), file: file, line: line
end
