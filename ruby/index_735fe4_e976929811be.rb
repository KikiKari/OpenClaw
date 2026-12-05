#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "65deeb2062d8a0f3220a78be73cf0a51c7d9adfa902b88014c176e6ea2f187d4", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "ruby"}
# index.html — portiert nach ruby
# Quelle: html, OpenClaw@main:index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

class HtmlBuilder
  VOID_ELEMENTS = %w[area base br col embed hr img input link meta param source track wbr].freeze

  def initialize
    @lines = []
    @depth = 0
  end

  def doctype(value = "html")
    @lines << "#{'  ' * @depth}<!DOCTYPE #{value}>"
  end

  def comment(lines)
    lines = Array(lines)
    @lines << "#{'  ' * @depth}<!--"
    lines.each do |line|
      if line.empty?
        @lines << ""
      else
        @lines << "#{'  ' * (@depth + 1)}#{line}"
      end
    end
    @lines << "#{'  ' * @depth}-->"
  end

  def tag(name, attrs = [], self_closing: false, text: nil, &block)
    attr_str = attrs.map { |k, v| v.nil? ? " #{k}" : " #{k}=\"#{escape_attr(v)}\"" }.join

    if self_closing || VOID_ELEMENTS.include?(name)
      @lines << "#{'  ' * @depth}<#{name}#{attr_str} />"
    elsif text
      @lines << "#{'  ' * @depth}<#{name}#{attr_str}>#{escape_text(text)}</#{name}>"
    elsif block
      @lines << "#{'  ' * @depth}<#{name}#{attr_str}>"
      @depth += 1
      block.call
      @depth -= 1
      @lines << "#{'  ' * @depth}</#{name}>"
    else
      @lines << "#{'  ' * @depth}<#{name}#{attr_str}></#{name}>"
    end
  end

  def text(content)
    @lines << "#{'  ' * @depth}#{escape_text(content)}"
  end

  def raw(content)
    @lines << "#{'  ' * @depth}#{content}"
  end

  def render
    @lines.join("\n") + "\n"
  end

  private

  def escape_attr(value)
    value.to_s
         .gsub('&', '&amp;')
         .gsub('"', '&quot;')
         .gsub('<', '&lt;')
         .gsub('>', '&gt;')
  end

  def escape_text(value)
    value.to_s
         .gsub('&', '&amp;')
         .gsub('<', '&lt;')
         .gsub('>', '&gt;')
  end
end

builder = HtmlBuilder.new

builder.doctype("html")

builder.tag("html", [["lang", "de"]]) do
  builder.tag("head") do
    builder.tag("meta", [["charset", "utf-8"]], self_closing: true)
    builder.tag("link", [["rel", "icon"], ["href", "/favicon.ico"]], self_closing: true)
    builder.tag("meta", [["name", "viewport"], ["content", "width=device-width, initial-scale=1"]], self_closing: true)
    builder.tag("meta", [["name", "theme-color"], ["content", "#0b1020"]], self_closing: true)
    builder.tag(
      "meta",
      [
        ["name", "description"],
        ["content", "OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch."]
      ],
      self_closing: true
    )
    builder.tag("link", [["rel", "apple-touch-icon"], ["href", "/logo192.png"]], self_closing: true)

    builder.comment([
      "manifest.json provides metadata used when your web app is installed on a",
      "user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/"
    ])

    builder.tag("link", [["rel", "manifest"], ["href", "/manifest.json"]], self_closing: true)
    builder.tag("title", [], text: "OpenClaw")
  end

  builder.tag("body") do
    builder.tag("noscript", [], text: "You need to enable JavaScript to run this app.")
    builder.tag("div", [["id", "root"]])

    builder.comment([
      "This HTML file is a template.",
      "If you open it directly in the browser, you will see an empty page.",
      "",
      "You can add webfonts, meta tags, or analytics to this file.",
      "The build step will place the bundled scripts into the <body> tag.",
      "",
      "To begin the development, run `npm start` or `yarn start`.",
      "To create a production bundle, use `npm run build` or `yarn build`."
    ])
  end

  builder.tag("script", [["type", "module"], ["src", "/src/index.jsx"]])
end

output_path = ARGV[0] || "index.html"
File.write(output_path, builder.render)
