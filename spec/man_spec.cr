# spec/man_spec.cr

require "./spec_helper"

private HEAD = ".TH CAT 1\n"
private MDOC = ".Dd January 1, 2026\n.Dt CAT 1\n.Os\n"

# Expects *source* to be formatted as *expected*, and *expected* to stay as it is.
private def expect_man(source : String, expected : String, file = __FILE__, line = __LINE__) : Nil
  Fmt::Man.format(source).should eq(expected), file: file, line: line
  Fmt::Man.format(expected).should eq(expected), file: file, line: line
end

private def expect_same(source : String, file = __FILE__, line = __LINE__) : Nil
  expect_man(source, source, file, line)
end

describe Fmt::Man do
  describe "whitespace" do
    it "removes spaces at line ends" do
      expect_man "#{HEAD}.SH NAME  \ncat \\- join  \n.B x \n.\\\" note  \n", "#{HEAD}.SH NAME\ncat \\- join\n.B x\n.\\\" note\n"
      expect_man "#{HEAD}text\n  \ntext\n", "#{HEAD}text\n\ntext\n"
    end

    it "keeps spaces that are output" do
      expect_same "#{HEAD}text\\ \n"
      expect_same "#{HEAD}\\fB \ntext\n"
      expect_same "#{HEAD}.ds x text  \n"
      expect_same "#{HEAD}text\t\n\t\ntext\n"
    end

    it "keeps macro bodies that start in a condition" do
      expect_same "#{HEAD}.if n \\{\\\n.de XX\n.SH A\n\ntext  \n..\n.\\}\n"
    end

    it "keeps continued lines" do
      expect_same "#{HEAD}one\\\ntwo  \n"
      expect_man "#{HEAD}one\\\\  \n", "#{HEAD}one\\\\\n"
    end

    it "ends the page with a newline" do
      expect_man "#{HEAD}text", "#{HEAD}text\n"
      expect_man ".TH CAT 1\r\ntext  \r\ntext", ".TH CAT 1\r\ntext\r\ntext\r\n"
    end

    it "adds no newline inside a table without an end" do
      expect_same "#{HEAD}.TS\nl r.\na\tb"
    end

    it "keeps blank lines that are output" do
      expect_same "#{HEAD}one\n\n\ntwo\n\n.SH B\ntext\n\n"
      expect_same "#{HEAD}.nf\none\n\n\ntwo\n.fi\n"
      expect_same "#{HEAD}.IP x\n\ntext\n"
    end
  end

  describe "macros" do
    it "removes blank lines right below headings and paragraph macros" do
      expect_man "#{HEAD}\n.SH A\n\n\ntext\n.SS B\n\ntext\n.PP\n\ntext\n.TP\n\ntag\ntext\n",
        "#{HEAD}.SH A\ntext\n.SS B\ntext\n.PP\ntext\n.TP\ntag\ntext\n"
    end

    it "keeps the blank line below a heading without a title" do
      expect_same "#{HEAD}.SH\n\nTitle\ntext\n"
      expect_same "#{HEAD}.SH \"\"\n\ntext\n"
    end

    it "removes paragraph macros next to a heading or another one" do
      expect_man "#{HEAD}.SH A\n.PP\ntext\n.LP\n.P\ntext\n.PP\n.SH B\ntext\n",
        "#{HEAD}.SH A\ntext\n.LP\ntext\n.SH B\ntext\n"
    end

    it "keeps paragraph macros that do something" do
      expect_same "#{HEAD}.SH A\ntext\n.PP\ntext\n.PP\n.B x\n"
    end

    it "keeps everything while a tag is missing" do
      {".TP", ".TQ", ".TP 4", ".it 1 x"}.each do |call|
        expect_same "#{HEAD}#{call}\n.PP\n.SH A\ntext\n"
        expect_same "#{HEAD}#{call}\n.SH A\n\ntext\n"
        expect_man "#{HEAD}#{call}\ntag\n.PP\n.SH A\ntext\n", "#{HEAD}#{call}\ntag\n.SH A\ntext\n"
      end
    end

    it "keeps everything after a tag that comes too late" do
      {".TP\n.PP\n.B x\n", ".TP\n.HP\nx\n", ".TP\n.if t \\{\\\nx\n.\\}\n", ".if n \\{\\\n.TP\n"}.each do |start|
        expect_same "#{HEAD}#{start}.PP\n.SH A\ntext\n"
      end
    end

    it "does not take a line after an empty string for a tag" do
      expect_same "#{HEAD}.TP\n\\*x.\n.PP\n.SH A\ntext\n"
    end

    it "goes on after a macro that the page defines itself" do
      own = "#{HEAD}.de BE\n.fi\n..\n.BE\n"
      expect_man "#{own}.PP\ntext\ntext\n.PP\n.SH A\n", "#{own}.PP\ntext\ntext\n.SH A\n"
    end

    it "keeps macros that the page defines itself" do
      expect_same "#{HEAD}.de PP\n.br\n..\n.SH A\n.PP\ntext\n"
      expect_same "#{HEAD}.rn PP XX\n.SH A\n.PP\ntext\n"
    end

    it "formats mdoc pages" do
      expect_man "#{MDOC}.Sh NAME \n\n.Nm cat\n.Sh A\n.Pp\ntext\n.Pp\n.Pp\ntext\n.Pp\n.Ss B\ntext\n",
        "#{MDOC}.Sh NAME\n.Nm cat\n.Sh A\ntext\n.Pp\ntext\n.Ss B\ntext\n"
    end
  end

  describe "copied text" do
    it "keeps macro bodies and ignored text" do
      expect_same "#{HEAD}.de XX\n.PP\n.PP\ntext  \n..\ntext\n"
      expect_same "#{HEAD}.ig END\n.PP\n.PP\ntext  \n.END\ntext\n"
    end

    it "formats again after a macro body" do
      expect_man "#{HEAD}.de XX\ntext  \n..\ntext  \n", "#{HEAD}.de XX\ntext  \n..\ntext\n"
    end

    it "keeps tables and equations" do
      expect_same "#{HEAD}.TS\nl r.\na\tb  \n\n.TE\ntext\n"
      expect_same "#{HEAD}.EQ\nx  \n.EN\ntext\n"
    end

    it "keeps everything below a change of the syntax" do
      expect_same "#{HEAD}.cc !\n.PP\n.PP\ntext  \n"
      expect_same "#{HEAD}.eo\n.PP\n.PP\ntext  "
    end
  end

  it "keeps text that is no man page" do
    expect_same ""
    expect_same "text  \n\n\n.PP\n.PP\n"
    expect_same ".so man1/cat.1"
  end

  it "refuses invalid UTF-8" do
    expect_raises(ArgumentError, "not valid UTF-8") { Fmt::Man.format(".TH CAT 1\n\xff\n") }
  end
end
