# src/fmt/asciidoc/rules.cr

require "docutil"
require "../line"
require "../null_builder"

module Fmt::AsciiDoc
  # :nodoc:
  # What `Layout` needs to know about AsciiDoc.
  module Rules
    # Lines that open and close a block.
    private DELIMITER = /\A(?:--|```|-{4,}|={4,}|\*{4,}|_{4,}|\.{4,}|\+{4,}|[|,:!]={3,})\z/

    # A section title on one line. The document title has one mark and is left out: a blank line would end the document
    # header below it.
    private TITLE = /\A(?:={2,6}|\#{2,6})[ \t]+\S/

    # A line that makes the line above it a title, if both are about as long.
    private UNDERLINE = /\A([=\-~^+])\1+\z/

    # A term without its definition, or a list continuation without its block.
    private OPEN_END = /(?:(?:::|;;)|\A\+)\z/

    # An escaped preprocessor directive.
    private ESCAPED = /\A\\(?:include|ifdef|ifndef|ifeval|endif)::/

    # Returns the blocks up to the first one that readers may end elsewhere. All lines after it stay as they are.
    def self.regions(lines : Array(Line)) : Array(DocUtil::Region)
      regions = NullBuilder.regions(DocUtil::AsciiDoc::Parser.new(Builder.new, NullBuilder::Node.new), lines)
      # Some readers take a line of other blanks, such as no-break spaces, for text.
      if row = lines.index { |line| !line.blank? && line.text.blank? }
        regions = regions.take_while { |region| region.last < row }
      end
      # Asciidoctor reads an escaped directive in another way if the blank lines before it change.
      regions = regions.take_while { |region| ends_itself?(lines, region) || !escaped?(lines, region) }
      unclear = regions.index { |region| unclear_end?(lines, region) }
      unclear ? regions.first(unclear + 1) : regions
    end

    def self.heading?(lines : Array(Line), region : DocUtil::Region) : String?
      return unless region.kind.heading? && lines[region.last].text.matches?(TITLE)
      lines[region.first..region.last].join
    end

    # Delimited blocks end at their last line.
    def self.ends_itself?(lines : Array(Line), region : DocUtil::Region) : Bool
      kind = region.kind
      return false unless kind.literal? || kind.quote? || kind.table? || kind.other?
      last = lines[region.last].text
      last.matches?(DELIMITER) && lines[region.first...region.last].any? { |line| line.text == last }
    end

    private def self.escaped?(lines : Array(Line), region : DocUtil::Region) : Bool
      (region.first..region.last).any? { |row| lines[row].text.matches?(ESCAPED) }
    end

    # A heading with a delimiter above its title, an indented paragraph with one in it or right below it, a term or list
    # continuation that may take the next block, or text that may be a title underlined by the next block.
    private def self.unclear_end?(lines : Array(Line), region : DocUtil::Region) : Bool
      return false if ends_itself?(lines, region)
      return true if underlined?(lines, region) || lines[region.last].text.matches?(OPEN_END)
      last = region.kind.literal? ? Math.min(region.last + 1, lines.size - 1) : region.last
      (region.kind.literal? || region.kind.heading?) &&
        (region.first..last).any? { |row| lines[row].text.matches?(DELIMITER) }
    end

    private def self.underlined?(lines : Array(Line), region : DocUtil::Region) : Bool
      return false unless below = lines[region.last + 1]?
      below.text.matches?(UNDERLINE) && (below.text.size - lines[region.last].text.size).abs <= 1
    end

    private class Builder < DocUtil::AsciiDoc::Builder(NullBuilder::Node)
      include NullBuilder

      # Leaves the inside of blocks unread.
      def block(b : DocUtil::AsciiDoc::Block(Node)) : Node?
      end
    end
  end
end
