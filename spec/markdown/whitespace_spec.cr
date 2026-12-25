# spec/markdown/whitespace_spec.cr

require "../spec_helper"

describe Fmt::Markdown do
  describe "whitespace" do
    it "removes blanks at line ends" do
      expect_format "# Title \n\ntext \t\n\n> quote \n>  \n> text\n \n- item\t\n",
        "# Title\n\ntext\n\n> quote\n>\n> text\n\n- item\n"
    end

    it "writes hard breaks with two spaces" do
      expect_format "a    \nb  \nc  \n", "a  \nb  \nc\n"
      expect_format "> a   \nlazy\n", "> a  \nlazy\n"
      expect_unchanged "a\\\nb\n"
    end

    it "never makes a hard break of a backslash" do
      expect_unchanged "a\\ \nb\n"
      expect_format "a\\ \n", "a\\\n"
    end

    it "ends the document with one newline" do
      expect_format "text", "text\n"
      expect_format "text\n\n \n", "text\n"
      expect_format "a\r\nb", "a\r\nb\r\n"
      expect_format "```\ncode  ", "```\ncode  \n"
      expect_format "---\na: b\n---", "---\na: b\n---\n"
      expect_unchanged ""
    end

    it "keeps blanks in code, HTML and front matter" do
      expect_unchanged "```  \na  \n  \n```\n"
      expect_unchanged "    a  \n      \n    b\n"
      expect_unchanged "<div>  \na  \n</div>\n"
      expect_unchanged "---\na: b  \n---\n\ntext\n"
    end

    it "keeps blanks that hold an item without text open" do
      expect_unchanged "1.\n   \n   \n   a\n"
      expect_unchanged "-\n  \n  text\n"
    end
  end
end
