# src/fmt/markdown/line.cr

require "./row"

module Fmt::Markdown
  # :nodoc:
  enum Block : UInt8
    None
    # Paragraphs, tables, breaks and block quotes.
    Plain
    Heading
    List
    Code
    Html
  end

  # :nodoc:
  # Where the block *after* begins below its sibling *before*. The markers of the block quotes both are in end at
  # *quotes_stop*. *in_item* tells that both are in a list item.
  record Boundary, before : Block, after : Block, quotes_stop : Int32, in_item : Bool

  # :nodoc:
  # A line from *start* to its line ending at *stop*. Its text begins at *text_start*, after containers and
  # indentation, or at the last blank of the indentation in a lazy line. *opens* tells that the line begins a
  # container, *quotes* how many block quotes it goes on with.
  record Line, kind : Kind, start : Int32, text_start : Int32, stop : Int32, next_start : Int32, opens : Bool,
    quotes : Int32, boundary : Boundary? do
    enum Kind : UInt8
      Blank
      # Only the markers of containers that begin here.
      Marker
      Paragraph
      # Goes on with a paragraph, without the markers of its containers.
      Lazy
      Heading
      # Makes the paragraph above it a heading.
      Underline
      Break
      # Indented code, with the blank lines in it.
      Code
      # Fenced code, with its fences and blank lines.
      Fence
      # HTML, with the blank lines in it.
      Html
      Header
      Delimiter
      Row

      # Whether every byte of the line counts.
      def verbatim? : Bool
        code? || fence? || html?
      end
    end

    def text : Span
      Span.new(text_start, stop)
    end

    def prefix : Span
      Span.new(start, text_start)
    end

    def opens? : Bool
      opens
    end
  end
end
