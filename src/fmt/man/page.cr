# src/fmt/man/page.cr

require "../line"

module Fmt::Man
  # :nodoc:
  #
  # Edits the lines of one page. Blank lines are output in roff, so they are
  # only removed where the macro above swallows them.
  class Page
    # The macros of a package that swallow blank lines right below them.
    record Macros, headings : Array(String), paragraphs : Array(String), others : Array(String)

    # By the macro that starts a page.
    PACKAGES = {
      "TH" => Macros.new(%w[SH SS], %w[PP LP P], %w[TH TP]),
      "Dd" => Macros.new(%w[Sh Ss], %w[Pp Lp], %w[]),
    }

    # What the last written line was.
    private enum Above
      Other
      Heading
      Paragraph
      Opening
    end

    private REQUEST = /\A[.'][ \t]*([^ \t\\"]+)[ \t]*(.*)\z/
    # A comment, or a control character alone.
    private COMMENT = /\A[.'][ \t]*(?:\\".*)?\z/
    # Requests that run another request on the same line.
    private NESTING = %w[if ie el while nop]
    private NESTED  = /[.'][ \t]*(de1?|dei1?|am1?|ami1?|ig)(?![^ \t])[ \t]*(.*)\z/
    # Requests whose text is copied up to an end macro.
    private BODY = /\A(?:de1?|dei1?|am1?|ami1?|ig)\z/
    # Preprocessor input, by its first macro.
    private PREPROCESSED = {"TS" => "TE", "EQ" => "EN", "PS" => "PE", "GS" => "GE", "R1" => "R2", "[" => "]"}
    # Requests that change what a macro name means.
    private RENAMING = %w[rn als rm]
    # Requests after which lines can't be read by the usual rules.
    private RESYNTAX = /[.'][ \t]*(?:cc|c2|ec|eo|blm)(?![^ \t])/
    # Requests that take the rest of the line as it is, blanks included.
    private RAW = /[.'][ \t]*(?:ds1?|as1?|f?char|f?schar|tm[1c]?|ab|sy|pi|pso|m?so|nx|cf|trf|opena?|writec?)(?![^ \t])/
    # Requests and macros that wait for a line of text.
    private WAITING = /[.'][ \t]*(?:TP|TQ|itc?)(?![^ \t])/
    # What makes a wait endless: paragraph macros before the tag leave groff in
    # a state that lasts, and text in a condition may never come.
    private ENDLESS = /[.'][ \t]*(?:PP|LP|P|HP|if|ie|el|while)(?![^ \t])/
    # Macros that output their arguments as text.
    private FONTS  = %w[B I SM SB BI BR IB IR RB RI]
    private ESCAPE = /\\(?:["#].*|\[[^\]]*\]|\(..|.(?:\[[^\]]*\]|\(..|'[^']*'|[-+]?\w)?)/

    # A control line, if the strings before the control character are empty.
    private HIDDEN = /\A(?:\\\*(?:\[[^\]]*\]|\(..|.))+[ \t]*[.']/

    # Returns the lines of *source*, blanks at their ends included.
    def self.lines(source : String) : Array(Line)
      lines = [] of Line
      source.each_line(chomp: false) do |line|
        ending = line.ends_with?("\r\n") ? "\r\n" : line.ends_with?('\n') ? "\n" : ""
        lines << Line.new(line.rchop(ending), ending)
      end
      lines
    end

    # Returns the macros the page uses, or `nil` if it is no man page.
    def self.macros(lines : Array(Line)) : Macros?
      lines.each do |line|
        if (m = REQUEST.match(line.text)) && (macros = PACKAGES[m[1]]?)
          return macros
        end
      end
    end

    def initialize(@lines : Array(Line), @macros : Macros)
      @out = [] of Line
      @above = Above::Other
      # The macro that ends the text being copied.
      @until = nil.as(String?)
      @redefined = Set(String).new
      @continued = false
      @stopped = false
      # How many lines of text the macros above may still wait for. Until they
      # come, macros and blank lines that look useless can change the output.
      @waiting = 0
      # Whether the page itself called one of the macros that wait.
      @tagging = false
    end

    def format : String
      @lines.each { |line| add(line) }
      finish
      String.build { |io| @out.each { |line| io << line.text << line.ending } }
    end

    private def add(line : Line) : Nil
      text = line.text
      continued = @continued
      @continued = continues?(text)
      if @stopped
        copy(line)
      elsif continued
        # Below `\{\`, the line can be a macro.
        if !@until && (m = REQUEST.match(text))
          note(m[1], m[2], text)
        end
        copy(line)
      elsif last = @until
        @until = nil if ends?(text, last)
        copy(line)
      elsif text.starts_with?('.') || text.starts_with?('\'')
        control(line)
      elsif text.each_char.all?(' ')
        @out << Line.new("", line.ending) unless swallowed?
      else
        text_seen unless silent?(text) || text.ends_with?("\\c") || HIDDEN.matches?(text)
        copy(Line.new(strip(text), line.ending))
      end
    end

    private def control(line : Line) : Nil
      text = line.text
      return copy(COMMENT.matches?(text) ? Line.new(strip(text), line.ending) : line) unless m = REQUEST.match(text)
      name, args = m[1], m[2]
      note(name, args, text)
      line = Line.new(strip(text), line.ending) unless RAW.matches?(text)
      return copy(line) if @stopped || @until || @continued || @redefined.includes?(name)

      if @macros.headings.includes?(name)
        titled = titled?(args)
        @out.pop if titled && @above.paragraph? && @waiting == 0
        copy(line, titled ? Above::Heading : Above::Other)
      elsif @macros.paragraphs.includes?(name)
        bare = args.blank?
        copy(line, bare ? Above::Paragraph : Above::Other) unless bare && @waiting == 0 && (@above.heading? || @above.paragraph?)
      else
        copy(line, @macros.others.includes?(name) ? Above::Opening : Above::Other)
      end
    end

    # Notes what the macro *name* does to the lines below it.
    private def note(name : String, args : String, text : String) : Nil
      @stopped = true if RESYNTAX.matches?(text)
      open(name, args)
      wait(name, args, text)
    end

    # Counts the lines of text that the macro *name* waits for or outputs.
    private def wait(name : String, args : String, text : String) : Nil
      if @redefined.includes?(name)
        # It may wait for text itself, on top of a macro above.
        @waiting = Math.max(@waiting, 2)
      elsif @waiting > 0 && @tagging && ENDLESS.matches?(text)
        @waiting = Int32::MAX
      elsif WAITING.matches?(text)
        @waiting = Math.max(@waiting, 1)
        @tagging = true
      elsif @waiting > 0 && @macros.headings.includes?(name) && !titled?(args)
        @waiting = Math.max(@waiting, 2)
      elsif FONTS.includes?(name) && !silent?(args)
        text_seen
      end
    end

    # Counts a line of text.
    private def text_seen : Nil
      @waiting -= 1 if @waiting > 0
      @tagging = false if @waiting == 0
    end

    # Returns whether a blank line here is not output.
    private def swallowed? : Bool
      @above.opening? || (!@above.other? && @waiting == 0)
    end

    # Finds the text that the request *name* copies, and the macros it changes.
    private def open(name : String, args : String) : Nil
      if NESTING.includes?(name) && (m = NESTED.match(args))
        name, args = m[1], m[2]
      end
      words = args.split
      if BODY.matches?(name)
        macro_name = name == "ig" ? nil : words.shift?
        @redefined << macro_name if macro_name
        @until = words.first? || "."
      elsif last = PREPROCESSED[name]?
        @until = last
      elsif RENAMING.includes?(name)
        @redefined.concat(words)
      end
    end

    private def copy(line : Line, above : Above = Above::Other) : Nil
      @out << line
      @above = above
    end

    # Ends the page with a newline.
    private def finish : Nil
      return unless (last = @out.last?) && last.ending.empty? && !@continued && !@stopped && !@until
      ending = @lines.first.ending
      @out[-1] = Line.new(last.text, ending.empty? ? "\n" : ending)
    end

    # Returns whether *text* is a call of the macro *name*.
    private def ends?(text : String, name : String) : Bool
      return false unless text.starts_with?('.') || text.starts_with?('\'')
      rest = text[1..].lstrip(" \t")
      rest.starts_with?(name) && (rest.size == name.size || rest[name.size].in?(' ', '\t', '\\'))
    end

    # Returns whether a heading with *args* has its title on the same line.
    private def titled?(args : String) : Bool
      title = args.partition("\\\"")[0].strip(" \t\"")
      !title.empty? && !args.includes?("\\c")
    end

    # Returns whether the line below *text* belongs to it.
    private def continues?(text : String) : Bool
      escaped_end?(text)
    end

    # Returns *text* without the spaces at its end, unless they are output:
    # as part of an escape, after a tab, or on a line without other text.
    private def strip(text : String) : String
      short = text.rstrip(' ')
      return text if short.ends_with?('\t') || escaped_end?(short)
      short.starts_with?('\\') && silent?(short) ? text : short
    end

    # Returns whether *text* holds nothing but escapes and blanks.
    private def silent?(text : String) : Bool
      text.gsub(ESCAPE, "").blank?
    end

    # Returns whether *text* ends with an odd number of backslashes.
    private def escaped_end?(text : String) : Bool
      (text.size - text.rstrip('\\').size).odd?
    end
  end
end
