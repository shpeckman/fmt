# spec/markdown/tables_spec.cr

require "../spec_helper"

private TABLE   = "| a | long |\n| - | - |\n| wide | b |\n"
private ALIGNED = "| a    | long |\n|------|------|\n| wide | b    |\n"

describe Fmt::Markdown do
  describe "tables" do
    it "aligns the columns" do
      expect_format <<-SOURCE, <<-EXPECTED
        | Status | Meaning |
        | --- | --- |
        | 0 | answered, or "yes" in `confirm` |
        | 1 | an error, nothing selected (esc in `choose`), or "no" in `confirm` |
        | 80 | a wrong flag |
        | 124 | `--timeout` ran out, except in `confirm` |
        | 130 | aborted with ctrl+c |
        SOURCE
        | Status | Meaning                                                            |
        |--------|--------------------------------------------------------------------|
        | 0      | answered, or "yes" in `confirm`                                    |
        | 1      | an error, nothing selected (esc in `choose`), or "no" in `confirm` |
        | 80     | a wrong flag                                                       |
        | 124    | `--timeout` ran out, except in `confirm`                           |
        | 130    | aborted with ctrl+c                                                |

        EXPECTED
    end

    it "shrinks columns that are too wide" do
      expect_format "| a     | b |\n|-------|---|\n| c     | d |\n", "| a | b |\n|---|---|\n| c | d |\n"
    end

    it "pads cells by the alignment of their column" do
      expect_format "| none | left | right | center |\n| - | :- | -: | :-: |\n| a | b | c | d |\n",
        "| none | left | right | center |\n|------|:-----|------:|:------:|\n| a    | b    |     c |   d    |\n"
    end

    it "adds outer pipes" do
      expect_format "a | b\n-- | --\nlong | c\n", "| a    | b |\n|------|---|\n| long | c |\n"
    end

    it "keeps empty columns" do
      expect_format "| | |\n|-|:-:|\n| | |\n", "|   |   |\n|---|:-:|\n|   |   |\n"
    end

    it "aligns every table" do
      expect_format "#{TABLE}\ntext\n\n#{TABLE}", "#{ALIGNED}\ntext\n\n#{ALIGNED}"
    end

    it "aligns a table right after a paragraph, up to the next block" do
      expect_format "text\n#{TABLE}# Title\n", "text\n#{ALIGNED}\n# Title\n"
    end
  end

  describe "cells" do
    it "splits at pipes in code but not at escaped ones" do
      expect_format "| a | b |\n|-|-|\n| `x \\| y` | \\| |\n| `x | y` |\n",
        "| a        | b  |\n|----------|----|\n| `x \\| y` | \\| |\n| `x       | y` |\n"
    end

    it "measures the columns text takes" do
      expect_format "| a | b |\n|-|-|\n| 日本 | x |\n| e\u0301 | x |\n| ✅ | x |\n| 👩‍💻 | x |\n| ⚠️ | x |\n",
        "| a    | b |\n|------|---|\n| 日本 | x |\n| e\u0301    | x |\n| ✅   | x |\n| 👩‍💻   | x |\n| ⚠️   | x |\n"
    end

    it "fills up short rows" do
      expect_format "| a | b |\n|-|-|\n| long |\n", "| a    | b |\n|------|---|\n| long |   |\n"
    end

    it "keeps rows with too many cells or without a pipe" do
      expect_format "| a | b |\n|-|-|\n| 1 | 2 | 3 |\ntext\n| long | c |\n",
        "| a    | b |\n|------|---|\n| 1 | 2 | 3 |\ntext\n| long | c |\n"
    end
  end

  describe "containers" do
    it "aligns tables in block quotes" do
      expect_format TABLE.gsub(/^/m, "> ").rchop("> "), ALIGNED.gsub(/^/m, "> ").rchop("> ")
    end

    it "aligns tables in list items" do
      expect_format "1. text\n\n   | a | b |\n   |-|-|\n   | long | c |\n",
        "1. text\n\n   | a    | b |\n   |------|---|\n   | long | c |\n"
      expect_format "- | a | b |\n  |-|-|\n  | long | c |\n", "- | a    | b |\n  |------|---|\n  | long | c |\n"
    end

    it "aligns tables indented as far as code in nested items" do
      expect_format "- a\n  - b\n\n    | a | b |\n    |-|-|\n    | long | c |\n",
        "- a\n  - b\n\n    | a    | b |\n    |------|---|\n    | long | c |\n"
    end

    it "aligns tables between HTML tags" do
      expect_format "<details>\n\n#{TABLE}\n</details>\n", "<details>\n\n#{ALIGNED}\n</details>\n"
    end
  end

  describe "other text" do
    it "keeps code" do
      expect_unchanged "```\n#{TABLE}```\n"
      expect_unchanged "~~~~ md\n```\n~~~\n#{TABLE}~~~~\n"
      expect_unchanged "- a\n\n  ```\n  | a | b |\n  |-|-|\n  ```\n"
      expect_unchanged TABLE.gsub(/^/m, "    ").rchop("    ")
      expect_unchanged "```\n#{TABLE}"
    end

    it "keeps HTML and front matter" do
      expect_unchanged "<!--\n\n#{TABLE}\n-->\n"
      expect_unchanged "<pre>\n\n#{TABLE}\n</pre>\n"
      expect_unchanged "<div>\n#{TABLE}</div>\n"
      expect_unchanged "---\na: |\n  x\n\n#{TABLE}---\n"
    end

    it "keeps text that only looks like a table" do
      expect_unchanged "a | b\n---\n"
      expect_unchanged "| a | b |\n|-|\n"
      expect_unchanged "| a | b |\n\n|-|-|\n"
      expect_unchanged "| a | b |\n"
      expect_format "a | b\n- | -\nlong | c\n", "a | b\n\n- | -\nlong | c\n"
      expect_unchanged "text\n|-|\n| a | b |\n|-|-|\n"
      expect_unchanged "text\n    |-|-|\n|-|-|\n| long | b |\n"
    end

    it "keeps line endings" do
      expect_format "text\r\n\r\n| a | b |\r\n|-|-|\r\n| long | c |",
        "text\r\n\r\n| a    | b |\r\n|------|---|\r\n| long | c |\r\n"
    end
  end

  it "never turns a header into code by the indentation of its delimiter row" do
    formatted = Fmt::Markdown.format("| a | b |\n     |-|-|\n| long | c |\n")
    formatted.should_not start_with "    "
  end

  it "aligns a table whose header is outside the container of its paragraph" do
    expect_format "> text\na | b\n> -|-\n> long | c\n", "> text\n> | a    | b |\n> |------|---|\n> | long | c |\n"
    expect_format "> text\n | a | b\n> -|-|-\n", "> text\n> |   | a | b |\n> |---|---|---|\n"
    expect_unchanged "> text\n | a | b |\n> |-|-|\n"
  end

  it "never moves a table into the list item before it" do
    expect_format "1. ~~~\n| a | b |\n   |-|-|\n", "1. ~~~\n| a | b |\n|---|---|\n"
  end

  it "counts up a list in the same pass that takes the tabs out of its table" do
    expect_format "9. a\n9. b\n\ta | b\n    |-|-|\n", "9. a\n10. b\n     | a | b |\n     |---|---|\n"
  end

  it "refuses text that is not UTF-8" do
    expect_raises(ArgumentError, "not valid UTF-8") { Fmt::Markdown.format("\xFF") }
  end
end
