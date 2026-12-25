# src/fmt/ignore.cr

# :nodoc:
#
# The rules of one ignore file in `.gitignore` syntax, for the paths below its
# folder.
class Fmt::Ignore
  # :nodoc:
  record Rule, pattern : Regex, negated : Bool, folder : Bool do
    def matches?(path : String, folder : Bool) : Bool
      (folder || !@folder) && @pattern.matches?(path)
    end
  end

  # The named character sets, which hold only ASCII in git.
  private CLASSES = {
    "alnum"  => "0-9A-Za-z",
    "alpha"  => "A-Za-z",
    "blank"  => " \\t",
    "cntrl"  => "\\x00-\\x1f\\x7f",
    "digit"  => "0-9",
    "graph"  => "!-~",
    "lower"  => "a-z",
    "print"  => " -~",
    "punct"  => "!-\\/:-@\\[-`{-~",
    "space"  => " \\t\\n\\r",
    "upper"  => "A-Z",
    "xdigit" => "0-9A-Fa-f",
  }

  # A name that only a wildcard matches.
  private ANY = "\u{1}fmt"

  # Parses *text*, whose patterns are relative to the folder *base*. With an
  # empty *base*, the paths to match are relative as well.
  def self.parse(text : String, base : String = "") : Ignore
    rules = [] of Rule
    bytes(text.lchop("\u{FEFF}")).each_line do |line|
      rule(line).try { |rule| rules << rule }
    end
    new(base, rules)
  end

  def initialize(base : String, @rules : Array(Rule))
    @prefix = base.empty? || base.ends_with?('/') ? base : "#{base}/"
  end

  # Returns whether the last rule for *path* ignores it, or `nil` if there is
  # no rule for it. Does not look at the folders above *path*.
  def ignored?(path : String, folder : Bool) : Bool?
    below = below(path) || return
    @rules.reverse_each do |rule|
      return !rule.negated if rule.matches?(below, folder)
    end
    nil
  end

  # Returns the rules without those that hide *folder* or everything in it.
  # *above* holds *folder* and the folders above it, *hidden* tells whether one
  # of them is ignored.
  def reveal(folder : String, above : Array(String), hidden : Bool) : Ignore
    child = below(File.join(folder, ANY))
    folders = above.compact_map { |path| below(path) }
    rules = @rules.reject do |rule|
      next false if rule.negated
      # A rule for a folder that another rule brings back, such as `*` before
      # `!*/`, picks files. It is not there to hide the folder.
      next hidden if folders.any? { |path| rule.matches?(path, true) }
      child && rule.matches?(child, true)
    end
    Ignore.new(@prefix, rules)
  end

  private def below(path : String) : String?
    below = path.lchop?(@prefix) unless @prefix.empty?
    below = path if @prefix.empty?
    below.try { |name| Ignore.bytes(name) }
  end

  # Returns *text* with one character per byte, because git matches bytes: `?`
  # does not match a letter outside ASCII.
  protected def self.bytes(text : String) : String
    return text if text.ascii_only?
    String.build do |result|
      text.each_byte { |byte| result << byte.unsafe_chr }
    end
  end

  private def self.rule(line : String) : Rule?
    return if line.starts_with?('#')
    # Spaces at the end count only after a backslash.
    line = line.sub(/\A((?:\\.|[^\\])*?) +\z/, "\\1")
    negated = line.starts_with?('!')
    line = line.lchop if negated
    folder = line.ends_with?('/')
    line = line.rchop if folder
    return if line.empty?

    body = translate(line.lchop('/')) || return
    start = line.includes?('/') ? "\\A" : "(?:\\A|/)"
    Rule.new(Regex.new("#{start}#{body}\\z", Regex::Options::DOTALL), negated, folder)
  end

  # Returns the regular expression for *glob*, or `nil` if it is malformed, in
  # which case git matches nothing either.
  private def self.translate(glob : String) : String?
    chars = glob.chars
    index = 0
    String.build do |regex|
      while char = chars[index]?
        case char
        when '*'
          start = index
          while chars[index]? == '*'
            index += 1
          end
          deep = index - start > 1 && (start == 0 || chars[start - 1] == '/')
          if deep && index == chars.size
            regex << ".*"
          elsif deep && chars[index] == '/'
            regex << "(?:.*/)?"
            index += 1
          else
            regex << "[^/]*"
          end
        when '?'
          regex << "[^/]"
          index += 1
        when '['
          found = set(chars, index + 1) || return
          regex << found[0]
          index = found[1]
        when '\\'
          escaped = chars[index + 1]? || return
          regex << Regex.escape(escaped.to_s)
          index += 2
        else
          regex << Regex.escape(char.to_s)
          index += 1
        end
      end
    end
  end

  # Returns the regular expression for the set that starts at *index*, after
  # its bracket, and the index after the set.
  private def self.set(chars : Array(Char), index : Int32) : {String, Int32}?
    negated = chars[index]?.in?('!', '^')
    index += 1 if negated
    first = index
    items = String.build do |regex|
      while (char = chars[index]? || return) != ']' || index == first
        if char == '[' && chars[index + 1]? == ':'
          stop = chars.index(']', index + 2) || return
          if stop > index + 2 && chars[stop - 1] == ':'
            name = chars[index + 2...stop - 1].join
            regex << (CLASSES[name]? || return)
            index = stop + 1
            next
          end
        end

        low, index = literal(chars, index) || return
        high = low
        if chars[index]? == '-' && chars[index + 1]? && chars[index + 1] != ']'
          high, index = literal(chars, index + 1) || return
        end
        # A reversed range still matches its first character.
        high = low if high < low
        regex << "\\x{" << low.ord.to_s(16) << "}-\\x{" << high.ord.to_s(16) << '}'
      end
    end

    if items.empty?
      {negated ? "[^/]" : "(?!)", index + 1}
    else
      {"(?!/)[#{'^' if negated}#{items}]", index + 1}
    end
  end

  private def self.literal(chars : Array(Char), index : Int32) : {Char, Int32}?
    index += 1 if chars[index]? == '\\'
    chars[index]?.try { |char| {char, index + 1} }
  end
end
