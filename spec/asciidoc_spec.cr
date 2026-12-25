# spec/asciidoc_spec.cr

require "./spec_helper"

# Expects *source* to be formatted as *expected*, and *expected* to stay as it is.
private def expect_adoc(source : String, expected : String, file = __FILE__, line = __LINE__) : Nil
  Fmt::AsciiDoc.format(source).should eq(expected), file: file, line: line
  Fmt::AsciiDoc.format(expected).should eq(expected), file: file, line: line
end

private def expect_same(source : String, file = __FILE__, line = __LINE__) : Nil
  expect_adoc(source, source, file, line)
end

describe Fmt::AsciiDoc do
  describe "headings" do
    it "puts blank lines around section titles" do
      expect_adoc "== One\nText\n\n=== Two\n* a\n", "== One\n\nText\n\n=== Two\n\n* a\n"
      expect_adoc "## One\nText\n", "## One\n\nText\n"
    end

    it "puts a blank line between a delimited block and a title" do
      expect_adoc "----\ncode\n----\n== One\n", "----\ncode\n----\n\n== One\n"
    end

    it "keeps the attributes of a title with it" do
      expect_adoc "Text\n\n\n[#id]\n== One\nText\n", "Text\n\n[#id]\n== One\n\nText\n"
    end

    it "keeps the document header together" do
      expect_same "= Title\nAn Author <a@example.org>\n:toc:\n\nText\n"
    end

    it "keeps what may be text of the block above" do
      expect_same "Text\n== No title\nText\n"
    end

    it "keeps titles above an escaped directive" do
      expect_same "[discrete]\n## One\n\\include::x[]\n"
    end
  end

  describe "blank lines and whitespace" do
    it "leaves one blank line between blocks" do
      expect_adoc "One\n\n\n\nTwo\n\n\n* a\n", "One\n\nTwo\n\n* a\n"
    end

    it "removes whitespace at the end of lines and around the document" do
      expect_adoc "\n\nOne  \ntwo +\t\n\n\n", "One\ntwo +\n"
    end

    it "ends with one newline" do
      expect_adoc "Text", "Text\n"
      expect_same ""
      expect_adoc "\n \n", ""
    end

    it "keeps line endings and a byte order mark" do
      expect_adoc "\uFEFF== One\r\nText", "\uFEFF== One\r\n\r\nText\r\n"
    end
  end

  it "keeps the inside of blocks" do
    expect_same "----\na\n\n\nb\n----\n"
    expect_same "====\nOne\n\n\nTwo\n====\n"
    expect_same "|===\n|a |b\n\n\n|1 |2\n|===\n"
    expect_same "* a\n\n\n* b\n"
  end

  it "keeps text in conditions" do
    expect_same "ifdef::x[]\nOne\n\n\nTwo\nendif::[]\n"
  end

  it "keeps everything after a block that readers may end elsewhere" do
    expect_same "term::\n\n\nText\n"
    expect_same " indented\n----\n\n\n== One\nText\n"
    expect_same "Text\n----\n\n\nMore\n"
    expect_same "One\n\u00A0\n== Two\nText\n"
    expect_same "[discrete]\n= One\n----\n=== Two\nText\n\n\nMore\n"
    expect_same "term:: def\n\n+\n\n== One\nText\n"
    expect_same " indented\n[discrete]\nterm::\n\n== One\nText\n"
  end

  it "keeps everything from an escaped directive on" do
    expect_same "One\n\n\n[quote]\n\\include::x[]\n\n\nTwo\n"
    expect_adoc "----\n\\include::x[]\n----\n\n\nTwo\n", "----\n\\include::x[]\n----\n\nTwo\n"
  end

  it "raises on invalid UTF-8" do
    expect_raises(ArgumentError, "not valid UTF-8") { Fmt::AsciiDoc.format("\xFF") }
  end
end
