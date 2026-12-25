# src/fmt/markdown/lists.cr

require "./row"
require "./scanner"

module Fmt::Markdown
  # :nodoc:
  # Uses `-` for bullets and counts numbered items up from the first number. The content of an item moves along when its
  # marker gets wider or narrower.
  module Lists
    private MAX_NUMBER = 999_999_999

    # What to change right before and at an offset: *spaces* to add, or to remove if negative, and a *marker* to replace
    # the *size* bytes of the old one.
    private record Edit, spaces : Int32 = 0, marker : String = "", size : Int32 = 0

    def self.format(source : String) : String
      lists = Scanner.new(source).lists
      return source if lists.empty?
      bytes = source.to_slice
      edits = {} of Int32 => Edit
      replace_bullets(bytes, lists, edits)
      lists.each { |list| renumber(list, edits) unless list.bullet? }
      return source if edits.empty?

      String.build(source.bytesize + edits.size) do |io|
        copied = 0
        edits.keys.sort!.each do |offset|
          edit = edits[offset]
          io.write bytes[copied...offset + Math.min(edit.spaces, 0)]
          edit.spaces.times { io << ' ' }
          io << edit.marker
          copied = offset + edit.size
        end
        io.write bytes[copied..]
      end
    end

    private def self.replace_bullets(bytes : Bytes, lists : Array(Scanner::List), edits : Hash(Int32, Edit)) : Nil
      # Lists side by side depend on each other's bullets, so either all change or none.
      return if lists.any? do |list|
                  list.bullet? && list.items.any? { |item| item.math? || only_bullets?(bytes, item.marker.start) }
                end
      bullets = {} of Scanner::List => Char
      lists.each do |list|
        next unless list.bullet?
        # With the same bullet, lists side by side would become one.
        bullet = bullets[list] = list.previous.try { |previous| bullets[previous]? } == '-' ? '*' : '-'
        next if list.char === bullet
        list.items.each { |item| edits[item.marker.start] = Edit.new(marker: bullet.to_s, size: 1) }
      end
    end

    # Whether the rest of the line from *offset* on is bullets that would be a thematic break if they were the same,
    # as in `* - -`.
    private def self.only_bullets?(bytes : Bytes, offset : Int32) : Bool
      count = 0
      while (byte = bytes[offset]?) && !(byte === '\n' || byte === '\r')
        if byte === '-' || byte === '*' || byte === '+'
          count += 1
        elsif !Span.blank?(byte)
          return false
        end
        offset += 1
      end
      count >= 3
    end

    private def self.renumber(list : Scanner::List, edits : Hash(Int32, Edit)) : Nil
      first = list.items.first.number
      return if first > MAX_NUMBER - list.items.size
      return unless list.items.each_with_index.all? { |item, index| movable?(item, first + index) }

      list.items.each_with_index do |item, index|
        number = first + index
        next if item.number == number
        marker = "#{number}#{list.char.unsafe_chr}"
        spaces = marker.bytesize - item.marker.size
        # The marker can be in the indentation of an outer item, which may have moved it already.
        edits[item.marker.start] = edit_at(edits, item.marker.start).copy_with(marker: marker, size: item.marker.size)
        next if spaces == 0
        item.runs.each do |offset|
          edit = edit_at(edits, offset)
          edits[offset] = edit.copy_with(spaces: edit.spaces + spaces)
        end
      end
    end

    private def self.edit_at(edits : Hash(Int32, Edit), offset : Int32) : Edit
      edits[offset]? || Edit.new
    end

    # Whether *item* can get *number* with the same lines in it as before.
    private def self.movable?(item : Scanner::Item, number : Int32) : Bool
      return true if item.number == number
      spaces = number.to_s.size + 1 - item.marker.size
      spaces == 0 || (!item.tabs? && item.outside < item.columns + spaces)
    end
  end
end
