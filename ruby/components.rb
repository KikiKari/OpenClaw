#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "172c31a2b72cd208d87242e7db7c7244e1d6a8499ad83adb6462c726d2f0e3b5", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "ruby"}
# components.css — portiert nach ruby
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/components.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

class StylesheetParser
  Node = Struct.new(:kind, :text, :children)

  def initialize(source)
    @source = source
    @index = 0
  end

  def parse
    parse_nodes(false)
  end

  private

  def parse_nodes(stop_at_closing_brace)
    nodes = []

    loop do
      skip_whitespace
      break if @index >= @source.length

      if @source[@index] == "}"
        @index += 1
        break if stop_at_closing_brace
        next
      end

      if @source[@index, 2] == "/*"
        nodes << Node.new(:comment, read_comment, nil)
        next
      end

      text, delimiter = read_segment
      text = text.strip

      case delimiter
      when "{"
        children = parse_nodes(true)
        nodes << Node.new(:block, text, children) unless text.empty?
      when ";"
        nodes << Node.new(:statement, text, nil) unless text.empty?
      when "}"
        nodes << Node.new(:statement, text, nil) unless text.empty?
        break if stop_at_closing_brace
      else
        nodes << Node.new(:statement, text, nil) unless text.empty?
        break
      end
    end

    nodes
  end

  def skip_whitespace
    @index += 1 while @index < @source.length && @source[@index].match?(/\s/)
  end

  def read_comment
    start = @index
    closing = @source.index("*/", @index + 2)

    if closing
      @index = closing + 2
    else
      @index = @source.length
    end

    @source[start...@index]
  end

  def read_segment
    start = @index
    quote = nil
    escaped = false
    parentheses = 0
    brackets = 0

    while @index < @source.length
      char = @source[@index]

      if quote
        if escaped
          escaped = false
        elsif char == "\\"
          escaped = true
        elsif char == quote
          quote = nil
        end
        @index += 1
        next
      end

      if @source[@index, 2] == "/*"
        closing = @source.index("*/", @index + 2)
        @index = closing ? closing + 2 : @source.length
        next
      end

      case char
      when "'", '"'
        quote = char
      when "("
        parentheses += 1
      when ")"
        parentheses -= 1 if parentheses.positive?
      when "["
        brackets += 1
      when "]"
        brackets -= 1 if brackets.positive?
      when "{"
        if parentheses.zero? && brackets.zero?
          text = @source[start...@index]
          @index += 1
          return [text, "{"]
        end
      when ";"
        if parentheses.zero? && brackets.zero?
          text = @source[start...@index]
          @index += 1
          return [text, ";"]
        end
      when "}"
        if parentheses.zero? && brackets.zero?
          text = @source[start...@index]
          @index += 1
          return [text, "}"]
        end
      end

      @index += 1
    end

    [@source[start...@index], nil]
  end
end

def render_nodes(nodes, depth = 0)
  indent = "  " * depth
  output = +""

  nodes.each do |node|
    case node.kind
    when :comment
      output << indent << node.text << "\n"
    when :statement
      output << indent << node.text << ";\n"
    when :block
      output << indent << node.text << " {\n"
      output << render_nodes(node.children, depth + 1)
      output << indent << "}\n"
    end
  end

  output
end

destination = ARGV.fetch(0) do
  abort "Usage: ruby generate_components.rb OUTPUT_FILE [SOURCE_FILE]"
end

source_path = ARGV[1] || File.join(__dir__, "components.css")
source = File.read(source_path, encoding: "UTF-8")
stylesheet = StylesheetParser.new(source).parse
File.write(destination, render_nodes(stylesheet), encoding: "UTF-8")
