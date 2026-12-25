# spec/markdown/blank_lines_spec.cr

require "../spec_helper"

describe Fmt::Markdown do
  describe "blank lines" do
    it "leaves one of several" do
      expect_format "a\n\n\n\nb\n", "a\n\nb\n"
      expect_format "> a\n>\n>\n> b\n", "> a\n>\n> b\n"
      expect_format "- a\n\n\n  b\n", "- a\n\n  b\n"
      expect_format "---\na: b\n---\n\n\ntext\n", "---\na: b\n---\n\ntext\n"
    end

    it "separates headings, lists and code from what is around them" do
      expect_format "# A\ntext\n## B\n### C\n", "# A\n\ntext\n\n## B\n\n### C\n"
      expect_format "***\nTitle\n===\ntext\n", "***\n\nTitle\n===\n\ntext\n"
      expect_format "text\n- a\n- b\n# A\n", "text\n\n- a\n- b\n\n# A\n"
      expect_format "text\n```\ncode\n```\ntext\n", "text\n\n```\ncode\n```\n\ntext\n"
    end

    it "separates them in block quotes" do
      expect_format "> # A\n> text\n", "> # A\n>\n> text\n"
    end

    it "uses the line ending of the document" do
      expect_format "# A\r\ntext\r\n", "# A\r\n\r\ntext\r\n"
    end

    it "adds none in list items" do
      expect_unchanged "- a\n  ```\n  code\n  ```\n  text\n- b\n  - c\n"
    end

    it "adds none next to HTML" do
      expect_unchanged "<!-- toc -->\n- a\n"
      expect_unchanged "# A\n<!-- comment -->\n"
    end

    it "adds none in formulas" do
      expect_unchanged "$$\na\n+ b\n$$\n"
    end

    it "keeps blank lines in code and HTML" do
      expect_unchanged "```\na\n\n\nb\n```\n"
      expect_unchanged "    a\n\n\n    b\n"
      expect_unchanged "<!--\n\n\n-->\n"
    end

    it "adds none that would be part of code without an end" do
      expect_unchanged "- ```\n# A\n"
    end

    it "keeps the one that ends an item without text" do
      expect_unchanged "-\n   \n\n\t* a\n"
    end
  end
end
