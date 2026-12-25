# spec/progress_spec.cr

require "./spec_helper"
require "../src/fmt/progress"

private def progress(total : Int32, *, visible : Bool = true, bar : Bool = false, delay : Time::Span = Time::Span.zero,
                     & : Fmt::Progress, IO ->) : String
  io = IO::Memory.new
  Fmt::Progress.show(io, total, visible: visible, bar: bar, delay: delay) { |progress| yield progress, io }
  io.to_s
end

private def line(text : String) : String
  "\r\e[K\e[?7l#{text}\e[?7h"
end

describe Fmt::Progress do
  it "shows the file and removes the line at the end" do
    progress(3, &.start("a.md")).should eq "#{line("[1/3] a.md")}\r\e[K"
  end

  it "shows nothing in a short run" do
    progress(1, delay: 1.minute) do |progress, io|
      progress.start("a.md")
      progress.aside { io.puts "a.md" }
    end.should eq "a.md\n"
  end

  it "shows nothing unless visible" do
    progress(1, visible: false, bar: true) do |progress, io|
      progress.start("a.md")
      progress.aside { io.puts "a.md" }
    end.should eq "a.md\n"
  end

  it "shows a file that takes long" do
    progress(1, delay: 20.milliseconds) do |progress, io|
      progress.start("a.md")
      io.to_s.should eq ""
      sleep 60.milliseconds
    end.should eq "#{line("[1/1] a.md")}\r\e[K"
  end

  it "does not draw the line again while the file is the same" do
    progress(1) do |progress, _|
      progress.start("a.md")
      sleep 250.milliseconds
    end.should eq "#{line("[1/1] a.md")}\r\e[K"
  end

  it "keeps the progress bar of the terminal alive" do
    progress(1, bar: true) do |progress, _|
      progress.start("a.md")
      sleep 250.milliseconds
    end.should match /\A#{Regex.escape(line("[1/1] a.md"))}(\e\]9;4;3\e\\){2,}\r\e\[K\e\]9;4;0\e\\\z/
  end

  it "prints other text above the line" do
    progress(1) do |progress, io|
      progress.start("a.md")
      progress.aside { io.puts "a.md" }
    end.should eq "#{line("[1/1] a.md")}\r\e[Ka.md\n#{line("[1/1] a.md")}\r\e[K"
  end

  it "reports the finished files to the progress bar of the terminal" do
    progress(4, bar: true) do |progress, _|
      progress.start("a.md")
      progress.start("b.md")
      progress.aside { }
    end.should eq "#{line("[1/4] a.md")}\e]9;4;3\e\\\r\e[K#{line("[2/4] b.md")}\e]9;4;1;25\e\\\r\e[K\e]9;4;0\e\\"
  end

  it "removes the line if the block raises" do
    io = IO::Memory.new
    expect_raises(ArgumentError) do
      Fmt::Progress.show(io, 1, visible: true, bar: false, delay: Time::Span.zero) do |progress|
        progress.start("a.md")
        raise ArgumentError.new
      end
    end
    io.to_s.should end_with "\r\e[K"
  end

  it "does not send control characters or broken text in a path" do
    progress(1, &.start("a\e]0;x\a\n\xFF.md")).should eq "#{line("[1/1] a\u{FFFD}]0;x\u{FFFD}\u{FFFD}\u{FFFD}.md")}\r\e[K"
  end

  it "knows the terminals that have a progress bar" do
    Fmt::Progress.bar?({"TERM_PROGRAM" => "rex"}).should be_true
    Fmt::Progress.bar?({"TERM_PROGRAM" => "ghostty"}).should be_true
    Fmt::Progress.bar?({"WT_SESSION" => "0a1b"}).should be_true
    Fmt::Progress.bar?({"TERM_FEATURES" => "T3CwLrMSc7UUw9Ts3BFGsSyHNoSxFP"}).should be_true
    Fmt::Progress.bar?({"TERM_FEATURES" => "T3CwPa"}).should be_false
    Fmt::Progress.bar?({"TERM_PROGRAM" => "Apple_Terminal"}).should be_false
    Fmt::Progress.bar?(Hash(String, String).new).should be_false
  end

  it "needs a terminal" do
    Fmt::Progress.supported?(IO::Memory.new, {"TERM" => "xterm"}).should be_false
  end
end
