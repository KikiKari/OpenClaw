#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "e05a412fd604701f5d482148faf4323d4064bfc9d730b3c2030718b944b568b3", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "ruby"}
# template.html — portiert nach ruby
# Quelle: html, workspace@local:skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
# auch in: openclaw-css@local:workspace/skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

class HtmlNode
  VOID_ELEMENTS = %w[area base br col embed hr img input link meta param source track wbr].freeze

  attr_reader :name, :attributes, :children, :content, :raw

  def initialize(name: nil, attributes: {}, content: nil, raw: false)
    @name = name
    @attributes = attributes
    @content = content
    @raw = raw
    @children = []
  end

  def render(level = 0)
    indentation = "  " * level

    unless name
      escaped = raw ? content : escape_text(content)
      return escaped.to_s.lines.map { |line| "#{indentation}#{line}" }.join
    end

    attrs = attributes.map do |key, value|
      %( #{key}="#{escape_attribute(value)}")
    end.join

    opening = "#{indentation}<#{name}#{attrs}>"
    return "#{indentation}<#{name}#{attrs} />" if VOID_ELEMENTS.include?(name)
    return "#{opening}</#{name}>" if children.empty?

    if children.all? { |child| child.name.nil? && !child.raw }
      inline_content = children.map { |child| child.content.to_s }.join
      return "#{opening}#{escape_text(inline_content)}</#{name}>"
    end

    rendered_children = children.map { |child| child.render(level + 1) }.join("\n")
    "#{opening}\n#{rendered_children}\n#{indentation}</#{name}>"
  end

  private

  def escape_text(value)
    value.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
  end

  def escape_attribute(value)
    escape_text(value).gsub('"', "&quot;")
  end
end

class HtmlBuilder
  attr_reader :roots

  def initialize
    @roots = []
    @stack = []
  end

  def tag(name, attributes = {}, &block)
    node = HtmlNode.new(name: name, attributes: attributes)
    append(node)

    if block
      @stack.push(node)
      block.call
      @stack.pop
    end

    node
  end

  def text(value)
    append(HtmlNode.new(content: value.to_s))
  end

  def raw(value)
    append(HtmlNode.new(content: value.to_s, raw: true))
  end

  def render
    roots.map { |node| node.render }.join("\n")
  end

  private

  def append(node)
    if @stack.empty?
      roots << node
    else
      @stack.last.children << node
    end
  end
end

builder = HtmlBuilder.new

builder.tag("html", "lang" => "en") do
  builder.tag("head") do
    builder.tag("meta", "charset" => "UTF-8")
    builder.tag("meta", "name" => "viewport", "content" => "width=device-width, initial-scale=1.0")
    builder.tag("title") { builder.text("Session Export") }
    builder.tag("style") { builder.raw("{{CSS}}") }
  end

  builder.tag("body") do
    builder.tag("button", "id" => "hamburger", "title" => "Open sidebar") do
      builder.tag("svg", "width" => "14", "height" => "14", "viewBox" => "0 0 24 24",
                        "fill" => "currentColor", "stroke" => "none") do
        builder.tag("circle", "cx" => "6", "cy" => "6", "r" => "2.5")
        builder.tag("circle", "cx" => "6", "cy" => "18", "r" => "2.5")
        builder.tag("circle", "cx" => "18", "cy" => "12", "r" => "2.5")
        builder.tag("rect", "x" => "5", "y" => "6", "width" => "2", "height" => "12")
        builder.tag("path", "d" => "M6 12h10c1 0 2 0 2-2V8")
      end
    end

    builder.tag("div", "id" => "sidebar-overlay")

    builder.tag("div", "id" => "app") do
      builder.tag("aside", "id" => "sidebar") do
        builder.tag("div", "class" => "sidebar-header") do
          builder.tag("div", "class" => "sidebar-controls") do
            builder.tag("input", "type" => "text", "class" => "sidebar-search",
                                  "id" => "tree-search", "placeholder" => "Search...")
          end

          builder.tag("div", "class" => "sidebar-filters") do
            builder.tag("button", "class" => "filter-btn active", "data-filter" => "default",
                                  "title" => "Hide settings entries") do
              builder.text("Default")
            end
            builder.tag("button", "class" => "filter-btn", "data-filter" => "no-tools",
                                  "title" => "Default minus tool results") do
              builder.text("No-tools")
            end
            builder.tag("button", "class" => "filter-btn", "data-filter" => "user-only",
                                  "title" => "Only user messages") do
              builder.text("User")
            end
            builder.tag("button", "class" => "filter-btn", "data-filter" => "labeled-only",
                                  "title" => "Only labeled entries") do
              builder.text("Labeled")
            end
            builder.tag("button", "class" => "filter-btn", "data-filter" => "all",
                                  "title" => "Show everything") do
              builder.text("All")
            end
            builder.tag("button", "class" => "sidebar-close", "id" => "sidebar-close",
                                  "title" => "Close") do
              builder.text("✕")
            end
          end
        end

        builder.tag("div", "class" => "tree-container", "id" => "tree-container")
        builder.tag("div", "class" => "tree-status", "id" => "tree-status")
      end

      builder.tag("main", "id" => "content") do
        builder.tag("div", "id" => "header-container")
        builder.tag("div", "id" => "messages")
      end

      builder.tag("div", "id" => "image-modal", "class" => "image-modal") do
        builder.tag("img", "id" => "modal-image", "src" => "", "alt" => "")
      end
    end

    builder.tag("script", "id" => "session-data", "type" => "application/json") do
      builder.raw("{{SESSION_DATA}}")
    end

    builder.raw("<!-- Vendored libraries -->")
    builder.tag("script") do
      builder.raw("{\n{\nMARKED_JS;\n}\n}")
    end

    builder.raw("<!-- highlight.js -->")
    builder.tag("script") do
      builder.raw("{\n{\nHIGHLIGHT_JS;\n}\n}")
    end

    builder.raw("<!-- Main application code -->")
    builder.tag("script") do
      builder.raw("{\n{\nJS;\n}\n}")
    end
  end
end

output_path = ARGV.fetch(0) do
  abort "Usage: #{File.basename($PROGRAM_NAME)} OUTPUT_FILE"
end

File.write(output_path, "<!doctype html>\n#{builder.render}\n")
