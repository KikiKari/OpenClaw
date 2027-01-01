#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "dd3baf6d2b41989906345407439c9c9e49e7bd47ac409f151fd4f81f121db96b", "source_sha256": "96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836", "target_language": "ruby"}
# OnboardingandProjects_canvablock.html — portiert nach ruby
# Quelle: html, Manager: OnboardingandProjects_canvablock.html
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# Liest das HTML-Dokument als Struktur ein und schreibt es wieder aus.
# Aufruf: ruby generator.rb AUSGABEDATEI [QUELLDATEI]

Node = Struct.new(:opening, :children, :closing, :text)

class HtmlDocument
  VOID_ELEMENTS = %w[
    area base br col embed hr img input link meta param source track wbr
  ].freeze
  RAW_TEXT_ELEMENTS = %w[script style].freeze

  def initialize(source)
    @source = source
    @root = Node.new(nil, [], nil, nil)
    @stack = [@root]
  end

  def parse
    index = 0

    while index < @source.bytesize
      if @source.byteslice(index, 4) == "<!--"
        finish = @source.index("-->", index + 4)
        finish = finish ? finish + 3 : @source.bytesize
        append_text(@source.byteslice(index, finish - index))
        index = finish
      elsif @source.getbyte(index) == 60 && tag_start?(index)
        raw, finish = read_tag(index)
        if raw.start_with?("</")
          close_element(raw)
        else
          open_element(raw)
        end
        index = finish

        name = tag_name(raw)
        if !raw.start_with?("</") && RAW_TEXT_ELEMENTS.include?(name) && !self_closing?(raw)
          closing = /<\/\s*#{Regexp.escape(name)}\s*>/i.match(@source, index)
          if closing
            append_text(@source.byteslice(index, closing.begin(0) - index))
            close_element(closing[0])
            index = closing.end(0)
          else
            append_text(@source.byteslice(index, @source.bytesize - index))
            index = @source.bytesize
          end
        end
      else
        next_tag = @source.index("<", index)
        finish = next_tag || @source.bytesize
        append_text(@source.byteslice(index, finish - index))
        index = finish
      end
    end

    @root
  end

  def render(node = @root)
    return node.text if node.text
    node.children.map do |child|
      if child.text
        child.text
      else
        child.opening.to_s + render(child) + child.closing.to_s
      end
    end.join
  end

  private

  def tag_start?(index)
    tail = @source.byteslice(index, 256)
    tail.match?(/\A<\/?[A-Za-z][A-Za-z0-9:._-]*\b/) ||
      tail.start_with?("<!")
  end

  def read_tag(index)
    quote = nil
    cursor = index

    while cursor < @source.bytesize
      byte = @source.getbyte(cursor)
      if quote
        quote = nil if byte == quote
      elsif byte == 34 || byte == 39
        quote = byte
      elsif byte == 62
        return [@source.byteslice(index, cursor - index + 1), cursor + 1]
      end
      cursor += 1
    end

    [@source.byteslice(index, @source.bytesize - index), @source.bytesize]
  end

  def tag_name(raw)
    raw[/\A<\/?\s*([A-Za-z][A-Za-z0-9:._-]*)/, 1].to_s.downcase
  end

  def self_closing?(raw)
    raw.match?(/\/\s*>\z/)
  end

  def append_text(text)
    return if text.nil? || text.empty?
    @stack.last.children << Node.new(nil, nil, nil, text)
  end

  def open_element(raw)
    if raw.start_with?("<!")
      append_text(raw)
      return
    end

    node = Node.new(raw, [], nil, nil)
    @stack.last.children << node
    name = tag_name(raw)
    @stack << node unless self_closing?(raw) || VOID_ELEMENTS.include?(name)
  end

  def close_element(raw)
    name = tag_name(raw)
    match_index = @stack.rindex { |node| node.opening && tag_name(node.opening) == name }

    unless match_index
      append_text(raw)
      return
    end

    while @stack.length - 1 >= match_index
      node = @stack.pop
      node.closing = node.equal?(@stack[match_index - 1]) ? raw : nil if match_index.positive?
      if @stack.empty?
        @root.children << node
        @stack << @root
        break
      end
      break if node.opening && tag_name(node.opening) == name
    end
  end
end

output_path = ARGV[0]
abort "Aufruf: ruby #{File.basename($PROGRAM_NAME)} AUSGABEDATEI [QUELLDATEI]" unless output_path

source_path = ARGV[1] || File.join(__dir__, "OnboardingandProjects_canvablock.html")
source = File.binread(source_path)
document = HtmlDocument.new(source)
tree = document.parse

File.binwrite(output_path, document.render(tree))
