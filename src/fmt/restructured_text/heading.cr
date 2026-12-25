# src/fmt/restructured_text/heading.cr

require "docutil"
require "../line"
require "../width"

module Fmt::RestructuredText
  # :nodoc:
  # A title with a line of one repeated character below it, and maybe the same line above it.
  struct Heading
    # The shortest lines this formatter writes. A line above a title needs four characters to count as one.
    private MIN_BELOW = 3
    private MIN_ABOVE = 4

    # A shorter line below a title only counts if it is as long as the title.
    private MIN_SHORT = 4

    # Starts of lines that are read as another construct before a line below them is looked at: list items, line
    # blocks, comments, anonymous targets, doctests, fields, options and table borders.
    private OTHER_CONSTRUCT = /\A(?:(?:[-+*•‣⁃]|\||\.\.|__|>>>)(?: |\z)|:(?![: ]).*:(?: |\z)|[-+\/].*  |\+-[-+]*\+\z|=+(?: +=+)+\z)/

    # Returns the heading in *region*, or `nil` if it is none or readers may disagree on it.
    def self.at?(lines : Array(Line), region : DocUtil::Region) : Heading?
      return unless region.kind.heading?
      block = lines[region.first..region.last]
      case block.size
      when 2 then below(block[0], block[1])
      when 3 then around(block[0], block[1], block[2])
      end
    end

    private def self.below(title : Line, line : Line) : Heading?
      return unless title?(title.text) && adornment?(line.text)
      return if title.text.starts_with?(' ') || title.text.matches?(OTHER_CONSTRUCT)
      width = Width.by_character(title.text)
      return if line.text.size < Math.min(width, MIN_SHORT)
      new(title, line, Math.max(width, MIN_BELOW), above: false)
    end

    private def self.around(above : Line, title : Line, line : Line) : Heading?
      return unless title?(title.text) && adornment?(line.text)
      return if above.text != line.text || line.text.size < MIN_ABOVE
      # The space before the title is repeated after it.
      indent = title.text.size - title.text.lstrip(' ').size
      new(title, line, Math.max(indent + Width.by_character(title.text), MIN_ABOVE), above: true)
    end

    private def self.title?(text : String) : Bool
      !text.empty? && !adornment?(text.lstrip(' ')) && text.each_char.none?(&.control?)
    end

    private def self.adornment?(text : String) : Bool
      first = text[0]?
      !first.nil? && first.ascii? && !first.alphanumeric? && !first.whitespace? && text.each_char.all?(first)
    end

    private def initialize(@title : Line, @line : Line, @width : Int32, *, @above : Bool)
    end

    def to_s(io : IO) : Nil
      line = Line.new(@line.text[0].to_s * @width, @line.ending)
      io << line if @above
      io << @title << line
    end
  end
end
