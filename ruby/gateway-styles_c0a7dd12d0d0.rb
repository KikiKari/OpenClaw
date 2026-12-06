#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "c094fac8d298d614c2a36f3c1dc0aacf2e571e46a60cfcbc00cf6837b2c96b23", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "ruby"}
# gateway-styles.css — portiert nach ruby
# Quelle: css, OpenClaw@main:examples/gateway-styles.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

# Erzeugt das Stylesheet des OpenClaw Gateway Dashboards.

Rule = Struct.new(:selectors, :declarations, :compact)

class Stylesheet
  def initialize
    @items = []
  end

  def comment(text)
    @items << [:comment, text]
  end

  def rule(selectors, declarations, compact: false)
    @items << [:rule, Rule.new(selectors, declarations, compact)]
  end

  def to_s
    @items.map { |kind, payload|
      case kind
      when :comment then "/* #{payload} */"
      when :rule    then render(payload)
      end
    }.join("\n\n") + "\n"
  end

  private

  def render(rule)
    if rule.compact
      body = rule.declarations.map { |prop, value| "#{prop}: #{value};" }.join(" ")
      "#{rule.selectors} { #{body} }"
    else
      body = rule.declarations.map { |prop, value| "  #{prop}: #{value};" }.join("\n")
      "#{rule.selectors} {\n#{body}\n}"
    end
  end
end

sheet = Stylesheet.new

sheet.comment("OpenClaw Gateway Dashboard")

sheet.rule("*, *::before, *::after", [
  ["box-sizing", "border-box"],
  ["margin", "0"],
  ["padding", "0"],
], compact: true)

sheet.rule(":root", [
  ["--bg", "#0d1117"],
  ["--surface", "#161b22"],
  ["--border", "#30363d"],
  ["--text", "#e6edf3"],
  ["--muted", "#8b949e"],
  ["--green", "#3fb950"],
  ["--yellow", "#d29922"],
  ["--red", "#f85149"],
  ["--accent", "#58a6ff"],
])

sheet.rule("body", [
  ["background", "var(--bg)"],
  ["color", "var(--text)"],
  ["font-family", '-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif'],
  ["min-height", "100vh"],
])

sheet.rule("header", [
  ["display", "flex"],
  ["align-items", "center"],
  ["gap", "1rem"],
  ["padding", "1.25rem 2rem"],
  ["border-bottom", "1px solid var(--border)"],
  ["background", "var(--surface)"],
])

sheet.rule("header h1", [
  ["font-size", "1.25rem"],
  ["color", "var(--accent)"],
], compact: true)

sheet.rule(".badge", [
  ["padding", ".25rem .75rem"],
  ["border-radius", "999px"],
  ["font-size", ".75rem"],
  ["font-weight", "600"],
  ["background", "var(--border)"],
  ["color", "var(--muted)"],
])

sheet.rule(".badge.ok", [
  ["background", "#1a3a2a"],
  ["color", "var(--green)"],
], compact: true)

sheet.rule(".badge.warn", [
  ["background", "#3a2e0a"],
  ["color", "var(--yellow)"],
], compact: true)

sheet.rule(".badge.error", [
  ["background", "#3a1010"],
  ["color", "var(--red)"],
], compact: true)

sheet.rule("main", [
  ["padding", "2rem"],
  ["max-width", "960px"],
  ["margin", "0 auto"],
], compact: true)

sheet.rule(".grid", [
  ["display", "grid"],
  ["grid-template-columns", "repeat(auto-fit, minmax(260px, 1fr))"],
  ["gap", "1rem"],
  ["margin-bottom", "2rem"],
])

sheet.rule(".card", [
  ["background", "var(--surface)"],
  ["border", "1px solid var(--border)"],
  ["border-radius", "8px"],
  ["padding", "1.25rem"],
  ["position", "relative"],
])

sheet.rule(".card h2", [
  ["font-size", "1rem"],
  ["margin-bottom", ".25rem"],
], compact: true)

sheet.rule(".card .endpoint", [
  ["font-size", ".8rem"],
  ["color", "var(--muted)"],
], compact: true)

sheet.rule(".status-dot", [
  ["position", "absolute"],
  ["top", "1.25rem"],
  ["right", "1.25rem"],
  ["width", "10px"],
  ["height", "10px"],
  ["border-radius", "50%"],
  ["background", "var(--border)"],
])

sheet.rule(".status-dot.green", [
  ["background", "var(--green)"],
  ["box-shadow", "0 0 6px var(--green)"],
], compact: true)

sheet.rule(".status-dot.red", [
  ["background", "var(--red)"],
  ["box-shadow", "0 0 6px var(--red)"],
], compact: true)

sheet.rule(".metrics h2", [
  ["font-size", "1rem"],
  ["margin-bottom", "1rem"],
], compact: true)

sheet.rule("table", [
  ["width", "100%"],
  ["border-collapse", "collapse"],
  ["font-size", ".875rem"],
])

sheet.rule("th, td", [
  ["padding", ".625rem 1rem"],
  ["text-align", "left"],
  ["border-bottom", "1px solid var(--border)"],
])

sheet.rule("th", [
  ["color", "var(--muted)"],
  ["font-weight", "500"],
], compact: true)

sheet.rule("tr:last-child td", [
  ["border-bottom", "none"],
], compact: true)

if ARGV.empty?
  warn "Aufruf: #{$PROGRAM_NAME} <ausgabedatei>"
  exit 1
end

File.write(ARGV[0], sheet.to_s)
