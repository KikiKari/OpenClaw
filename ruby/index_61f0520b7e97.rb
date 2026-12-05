#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "d6f4470560865dfd0eb09a004a6c503ea62b0396e998e78531fd868eca2a9afb", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "ruby"}
# index.css — portiert nach ruby
# Quelle: css, OpenClaw@main:src/index.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

# Erzeugt das CSS-Dokument index.css und schreibt es in die als Parameter
# uebergebene Datei.

# Baut einen Font-Stack. Jede Gruppe wird mit ", " verbunden, die Gruppen
# werden durch einen Zeilenumbruch mit Einrueckung getrennt.
def font_stack(*groups)
  groups.map { |group| Array(group).join(", ") }.join(",\n    ")
end

class CssDeclaration
  attr_reader :property, :value

  def initialize(property, value)
    @property = property
    @value = value
  end

  def to_s
    "  #{@property}: #{@value};"
  end
end

class CssRule
  attr_reader :selector, :declarations

  def initialize(selector)
    @selector = selector
    @declarations = []
  end

  def declare(property, value)
    @declarations << CssDeclaration.new(property, value)
    self
  end

  def to_s
    body = @declarations.map(&:to_s).join("\n")
    "#{@selector} {\n#{body}\n}"
  end
end

class Stylesheet
  def initialize
    @rules = []
  end

  def rule(selector)
    r = CssRule.new(selector)
    yield r if block_given?
    @rules << r
    r
  end

  def to_s
    @rules.map(&:to_s).join("\n\n") + "\n"
  end
end

stylesheet = Stylesheet.new

stylesheet.rule("body") do |body|
  body.declare("margin", "0")
  body.declare(
    "font-family",
    font_stack(
      ["-apple-system", "BlinkMacSystemFont", "'Segoe UI'", "'Roboto'", "'Oxygen'"],
      ["'Ubuntu'", "'Cantarell'", "'Fira Sans'", "'Droid Sans'", "'Helvetica Neue'"],
      ["sans-serif"]
    )
  )
  body.declare("-webkit-font-smoothing", "antialiased")
  body.declare("-moz-osx-font-smoothing", "grayscale")
end

stylesheet.rule("code") do |code|
  code.declare(
    "font-family",
    font_stack(
      ["source-code-pro", "Menlo", "Monaco", "Consolas", "'Courier New'"],
      ["monospace"]
    )
  )
end

if ARGV.empty?
  warn "Aufruf: #{$PROGRAM_NAME} <ausgabedatei>"
  exit 1
end

File.write(ARGV[0], stylesheet.to_s)
