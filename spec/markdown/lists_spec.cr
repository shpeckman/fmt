# spec/markdown/lists_spec.cr

require "../spec_helper"

describe Fmt::Markdown do
  describe "bullets" do
    it "are hyphens" do
      expect_format "* a\n  + b\n* c\n", "- a\n  - b\n- c\n"
      expect_format "> * a\n", "> - a\n"
      expect_format "* [ ] a\n* [x] b\n", "- [ ] a\n- [x] b\n"
    end

    it "keep lists side by side apart" do
      expect_format "* a\n\n+ b\n\n- c\n", "- a\n\n* b\n\n- c\n"
    end

    it "never become a thematic break" do
      expect_unchanged "* - -\n"
    end

    it "stay in formulas, code and HTML" do
      expect_unchanged "$$\na\n+ b\n$$\n"
      expect_unchanged "```\n* a\n```\n"
      expect_unchanged "<div>\n* a\n</div>\n"
    end
  end

  describe "numbers" do
    it "count up from the first" do
      expect_format "1. a\n1. b\n1. c\n", "1. a\n2. b\n3. c\n"
      expect_format "3) a\n7) b\n", "3) a\n4) b\n"
      expect_format "0. a\n0. b\n", "0. a\n1. b\n"
    end

    it "move the content of their items" do
      expect_format "9. a\n9. b\n\n   text\n   - c\n", "9. a\n10. b\n\n    text\n    - c\n"
      expect_format "1. a\n10. b\n\n    text\n", "1. a\n2. b\n\n   text\n"
      expect_format "9. a\n9. b\n   1. c\n   1. d\n", "9. a\n10. b\n    1. c\n    2. d\n"
    end

    it "stay if other lines would get into an item, or tabs would shift" do
      expect_unchanged "1. a\n10. b\n\n   text\n"
      expect_unchanged "9. a\n9. b\n\n\ttext\n"
    end

    it "stay if they would get too long" do
      expect_unchanged "999999999. a\n1. b\n"
    end
  end
end
