# src/fmt/progress.cr

# :nodoc:
#
# Shows on a terminal which file is being formatted, as a line such as `[12/340] src/app.ts` that is updated in place, and
# in the progress bar of the terminal itself. Both are gone at the end.
class Fmt::Progress
  # Runs that take less than *DELAY* show nothing.
  private DELAY    = 500.milliseconds
  private INTERVAL = 100.milliseconds

  # The signals that end the program while the terminal is still there to clean up.
  private SIGNALS = {Signal::INT, Signal::TERM}

  # Without line wrap, the terminal cuts a long path at its edge.
  private CLEAR    = "\r\e[K"
  private WRAP_OFF = "\e[?7l"
  private WRAP_ON  = "\e[?7h"

  private BAR_BUSY = "\e]9;4;3\e\\"
  private BAR_OFF  = "\e]9;4;0\e\\"

  # Environment variables of the terminals that have a progress bar. Others may show its escape sequence as a desktop
  # notification.
  private BARS = {
    "WT_SESSION"    => /./,
    "ConEmuANSI"    => /\AON\z/,
    "TERM_PROGRAM"  => /\A(rex|ghostty|WezTerm)\z/,
    "TERM_FEATURES" => /P(?![a-z])/, # iTerm2
  }

  # Returns whether *io* is a terminal that can update a line in place.
  def self.supported?(io : IO, environment = ENV) : Bool
    io.tty? && environment["TERM"]? != "dumb"
  end

  # Returns whether the terminal has a progress bar of its own.
  def self.bar?(environment = ENV) : Bool
    BARS.any? { |name, value| environment[name]?.try &.matches?(value) }
  end

  # Yields a display for *total* files on *io*, which does nothing unless *visible*, and removes it after the block.
  def self.show(io : IO, total : Int32, *, visible : Bool = supported?(io), bar : Bool = bar?, delay : Time::Span = DELAY,
                & : self ->) : Nil
    progress = new(io, total, visible, bar, delay)
    begin
      yield progress
    ensure
      progress.finish
    end
  end

  protected def initialize(@io : IO, @total : Int32, @visible : Bool, @bar : Bool, delay : Time::Span)
    @mutex = Mutex.new
    @due = Time.instant + delay
    @count = 0
    @drawn = 0
    @path = ""
    @shown = false
    spawn { refresh } if @visible
  end

  # Shows *path* as the next file.
  def start(path : String) : Nil
    return unless @visible
    @count += 1
    @path = path.scrub.gsub { |char| char.control? ? Char::REPLACEMENT : char }
    @mutex.synchronize { draw if Time.instant >= @due }
    # Built-in formatters never wait, so signals would not be handled before the last file.
    Fiber.yield
  end

  # Yields to print something else on the terminal, without the line in its way.
  def aside(& : ->) : Nil
    @mutex.synchronize do
      @io.print CLEAR if @shown
      yield
      draw if @shown
    end
  end

  # Removes the display for good.
  def finish : Nil
    @visible = false
    @mutex.synchronize do
      next unless @shown
      @shown = false
      @io.print "#{CLEAR}#{BAR_OFF if @bar}"
      @io.flush
      SIGNALS.each &.reset
    end
  end

  # Shows the file that is being formatted when it takes long.
  private def refresh : Nil
    while @visible
      sleep Math.max(@due - Time.instant, 1.millisecond)
      @mutex.synchronize do
        next unless @visible && @count > 0 && Time.instant >= @due
        @drawn == @count ? keep_bar : draw
      end
    end
  end

  # Terminals may remove a bar that is not updated. The line stays as it is, since drawing it again could flicker.
  private def keep_bar : Nil
    if @bar
      @io.print bar
      @io.flush
    end
    @due = Time.instant + INTERVAL
  end

  # A single write, so that the terminal never shows half of it.
  private def draw : Nil
    clean_up_on_signals unless @shown
    @shown = true
    @io.print "#{CLEAR}#{WRAP_OFF}[#{@count}/#{@total}] #{@path}#{WRAP_ON}#{bar if @bar}"
    @io.flush
    @drawn = @count
    @due = Time.instant + INTERVAL
  end

  private def bar : String
    done = @count - 1
    done == 0 ? BAR_BUSY : "\e]9;4;1;#{done * 100 // @total}\e\\"
  end

  # The signal is sent again without the trap, so that the shell sees what ended the program.
  private def clean_up_on_signals : Nil
    SIGNALS.each &.trap do |signal|
      finish
      Process.signal(signal, Process.pid)
    end
  end
end
