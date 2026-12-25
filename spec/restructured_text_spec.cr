# spec/restructured_text_spec.cr

require "./spec_helper"

# Expects *source* to be formatted as *expected*, and *expected* to stay as it is.
private def expect_rst(source : String, expected : String, file = __FILE__, line = __LINE__) : Nil
  Fmt::RestructuredText.format(source).should eq(expected), file: file, line: line
  Fmt::RestructuredText.format(expected).should eq(expected), file: file, line: line
end

private def expect_same(source : String, file = __FILE__, line = __LINE__) : Nil
  expect_rst(source, source, file, line)
end

describe Fmt::RestructuredText do
  describe "headings" do
    it "makes the line below as long as the title" do
      expect_rst "Title\n==========\n", "Title\n=====\n"
      expect_rst "A long title\n====\n", "A long title\n============\n"
    end

    it "makes the lines around a title as long as it and its indent on both sides" do
      expect_rst "========\nTitle\n========\n", "=====\nTitle\n=====\n"
      expect_rst "==========\n Title\n==========\n", "=======\n Title\n=======\n"
    end

    it "keeps lines long enough to count" do
      expect_rst "A\n=====\n", "A\n===\n"
      expect_rst "======\nA\n======\n", "====\nA\n====\n"
    end

    it "counts wide characters as two columns" do
      expect_rst "日本語\n====\n", "日本語\n======\n"
    end

    it "keeps lines that are too short for a heading" do
      expect_same "Title\n==\n"
      expect_same "===\nABC\n===\n"
    end

    it "puts blank lines around headings" do
      expect_rst ".. _here:\nTitle\n=====\nText\n", ".. _here:\n\nTitle\n=====\n\nText\n"
    end
  end

  describe "blank lines" do
    it "leaves one between blocks and none at the start" do
      expect_rst "\n\nOne\n\n\n\nTwo\n\n\n* list\n", "One\n\nTwo\n\n* list\n"
    end

    it "keeps those inside of blocks" do
      expect_same "Code::\n\n    a\n\n\n    b\n\n.. code-block:: python\n\n   a\n\n\n   b\n"
      expect_same "* a\n\n\n* b\n"
    end

    it "adds none between directives, comments and targets" do
      expect_same ".. _a:\n.. _b:\n.. note\n.. image:: x.png\n"
    end
  end

  describe "whitespace" do
    it "removes blanks at line ends" do
      expect_rst "Text \t\n  \nCode::\n\n    a  \n   \n    b\n", "Text\n\nCode::\n\n    a\n\n    b\n"
    end

    it "ends with one newline" do
      expect_rst "Text", "Text\n"
      expect_rst "Text\n\n\n", "Text\n"
      expect_same ""
      expect_rst "\n \n", ""
    end

    it "keeps line endings and a byte order mark" do
      expect_rst "\uFEFFTitle\r\n=======\r\nText", "\uFEFFTitle\r\n=====\r\n\r\nText\r\n"
    end
  end

  it "keeps lines under text that is no title" do
    ["- item", "* item", "| line", "|", ".. comment", "..", "__ target", ">>> 1 + 1", ":field: value", "-a  option",
     "+---+---+", "=====  ==="].each do |text|
      expect_same "#{text}\n--------------\n"
    end
  end

  it "keeps headings right below another block" do
    expect_same "1. item\nTitle\n-------\n"
    expect_same "1. item\n.. _here:\nTitle\n-------\n"
  end

  it "keeps a line of one symbol between two lines" do
    expect_same "~~~~~~~~\n==\n~~~~~~~~\n- item\n"
  end

  it "takes numbers and markup for the start of a title" do
    expect_rst "1. Title\n==========\n", "1. Title\n========\n"
    expect_rst "*em* text\n============\n", "*em* text\n=========\n"
    expect_rst ":ref:`x` y\n============\n", ":ref:`x` y\n==========\n"
  end

  it "keeps a mark after blank lines out of the start" do
    expect_same "\n\uFEFFText\n"
  end

  it "keeps tables" do
    expect_same "+-----+---+\n| a   | b |\n+-----+---+\n\n====  ===\na     b\n====  ===\n1     2\n====  ===\n"
  end

  it "does not read included files" do
    expect_same ".. include:: /nonexistent/file.rst\n"
  end

  it "refuses text that is not UTF-8" do
    expect_raises(ArgumentError, "not valid UTF-8") { Fmt::RestructuredText.format("\xFF") }
  end
end
