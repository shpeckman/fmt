# src/fmt/restructured_text/rules.cr

require "docutil"
require "../line"
require "../null_builder"
require "./heading"

module Fmt::RestructuredText
  # :nodoc:
  # What `Layout` needs to know about reStructuredText.
  module Rules
    def self.regions(lines : Array(Line)) : Array(DocUtil::Region)
      NullBuilder.regions(DocUtil::RestructuredText::Parser.new(Builder.new, NullBuilder::Node.new), lines)
    end

    def self.heading?(lines : Array(Line), region : DocUtil::Region) : Heading?
      Heading.at?(lines, region)
    end

    # These blocks end at the first line that is not indented.
    def self.ends_itself?(lines : Array(Line), region : DocUtil::Region) : Bool
      kind = region.kind
      kind.target? || kind.comment? || kind.directive? || kind.footnote? || kind.substitution?
    end

    private class Builder < DocUtil::RestructuredText::Builder(NullBuilder::Node)
      include NullBuilder

      def text(node : Node, spans : Array(DocUtil::Span)) : Nil
      end

      def fields(entries : Array({Node, Array(Node)}), kind : DocUtil::RestructuredText::FieldKind) : Node
        Node.new
      end

      # Leaves directives unread, so that none opens another file.
      def directive(d : DocUtil::RestructuredText::Directive(Node)) : Node?
      end
    end
  end
end
