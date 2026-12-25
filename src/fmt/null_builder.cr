# src/fmt/null_builder.cr

require "docutil"
require "./line"

module Fmt
  # :nodoc:
  # Makes a docutil builder build nothing, as only the lines of blocks matter.
  module NullBuilder
    # Stands for every node.
    record Node

    # Returns the top-level blocks that *parser* finds in *lines*.
    def self.regions(parser, lines : Array(Line)) : Array(DocUtil::Region)
      parser.feed(String.build { |io| lines.each { |line| io << line.text << '\n' } })
      parser.regions
    end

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
  end
end
