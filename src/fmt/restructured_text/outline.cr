# src/fmt/restructured_text/outline.cr

require "docutil"
require "./line"

module Fmt::RestructuredText
  # :nodoc:
  # Finds the top-level blocks of a document.
  module Outline
    def self.regions(lines : Array(Line)) : Array(DocUtil::Region)
      parser = DocUtil::RestructuredText::Parser.new(Builder.new, Node.new)
      parser.feed(String.build { |io| lines.each { |line| io << line.text << '\n' } })
      parser.regions
    end

    # Stands for every node, as only the lines of blocks matter.
    private record Node

    # Builds nothing.
    private class Builder < DocUtil::RestructuredText::Builder(Node)
      def add(parent : Node, child : Node) : Nil
      end

      def remove(parent : Node, child : Node) : Nil
      end

      def text(node : Node, spans : Array(DocUtil::Span)) : Nil
      end

      def text(spans : Array(DocUtil::Span)) : Node
        Node.new
      end

      def heading(level : Int32, spans : Array(DocUtil::Span)) : Node
        Node.new
      end

      def rule : Node
        Node.new
      end

      def code(text : String, language : String) : Node
        Node.new
      end

      def column(children : Array(Node), gap : Int32) : Node
        Node.new
      end

      def quote(children : Array(Node), attribution : Node?) : Node
        Node.new
      end

      def list(items : Array(Node), tight : Bool, ordered : Bool, start : Int32, enumerator : DocUtil::Enumerator,
               delimiter : DocUtil::Delimiter) : Node
        Node.new
      end

      def definitions(entries : Array({Node, Array(Node)})) : Node
        Node.new
      end

      def table(columns : Int32, header : Bool, rows : Array(Array(DocUtil::Cell(Node)))) : Node
        Node.new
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
