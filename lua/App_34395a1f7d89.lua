#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "f87695acac6bd51c59915851ff910ec788a597f1af2456ce1cf8012fd0f2610a", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "lua"}
-- App.css — portiert nach lua
-- Quelle: css, OpenClaw@main:src/App.css
-- Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

local function decl(name, value)
  return { name = name, value = value }
end

local function rule(selectors, declarations)
  return { selectors = selectors, declarations = declarations }
end

local function render_declaration(declaration, indent)
  if type(declaration.value) == "table" then
    local lines = {}
    for i, value_line in ipairs(declaration.value) do
      local suffix = i < #declaration.value and "," or ""
      lines[#lines + 1] = indent .. "  " .. value_line .. suffix
    end
    return indent .. declaration.name .. ":\n" .. table.concat(lines, "\n") .. ";"
  end

  return indent .. declaration.name .. ": " .. declaration.value .. ";"
end

local function render_rule(css_rule)
  local lines = {}
  lines[#lines + 1] = table.concat(css_rule.selectors, ",\n") .. " {"

  for _, declaration in ipairs(css_rule.declarations) do
    lines[#lines + 1] = render_declaration(declaration, "  ")
  end

  lines[#lines + 1] = "}"
  return table.concat(lines, "\n")
end

local rules = {
  rule({ ":root" }, {
    decl("color-scheme", "dark"),
    decl("font-family", 'Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif'),
    decl("background", "#0b1020"),
    decl("color", "#eef2ff"),
  }),

  rule({ "*" }, {
    decl("box-sizing", "border-box"),
  }),

  rule({ "body" }, {
    decl("margin", "0"),
    decl("min-width", "320px"),
    decl("min-height", "100vh"),
    decl("background", {
      "radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem)",
      "radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem)",
      "linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)",
    }),
  }),

  rule({ ".page-shell" }, {
    decl("min-height", "100vh"),
    decl("display", "grid"),
    decl("place-items", "center"),
    decl("padding", "2rem"),
  }),

  rule({ ".hero-card" }, {
    decl("width", "min(100%, 56rem)"),
    decl("padding", "clamp(2rem, 6vw, 4.5rem)"),
    decl("border", "1px solid rgba(148, 163, 184, 0.28)"),
    decl("border-radius", "2rem"),
    decl("background", "rgba(15, 23, 42, 0.72)"),
    decl("box-shadow", "0 2rem 6rem rgba(0, 0, 0, 0.35)"),
    decl("backdrop-filter", "blur(18px)"),
  }),

  rule({ ".eyebrow" }, {
    decl("margin", "0 0 1rem"),
    decl("color", "#67e8f9"),
    decl("font-size", "0.8rem"),
    decl("font-weight", "700"),
    decl("letter-spacing", "0.18em"),
    decl("text-transform", "uppercase"),
  }),

  rule({ "h1" }, {
    decl("margin", "0"),
    decl("max-width", "12ch"),
    decl("font-size", "clamp(2.75rem, 8vw, 6rem)"),
    decl("line-height", "0.95"),
    decl("letter-spacing", "-0.06em"),
  }),

  rule({ ".lead" }, {
    decl("margin", "1.5rem 0 0"),
    decl("max-width", "42rem"),
    decl("color", "#cbd5e1"),
    decl("font-size", "clamp(1.05rem, 2vw, 1.35rem)"),
    decl("line-height", "1.65"),
  }),

  rule({ ".link-grid" }, {
    decl("display", "grid"),
    decl("gap", "0.85rem"),
    decl("margin-top", "2rem"),
  }),

  rule({ ".link-grid a" }, {
    decl("display", "flex"),
    decl("align-items", "center"),
    decl("justify-content", "space-between"),
    decl("gap", "1rem"),
    decl("padding", "1rem 1.15rem"),
    decl("border", "1px solid rgba(148, 163, 184, 0.25)"),
    decl("border-radius", "1rem"),
    decl("color", "#f8fafc"),
    decl("text-decoration", "none"),
    decl("background", "rgba(255, 255, 255, 0.06)"),
  }),

  rule({ ".link-grid a:hover", ".link-grid a:focus-visible" }, {
    decl("border-color", "rgba(103, 232, 249, 0.75)"),
    decl("outline", "none"),
    decl("background", "rgba(103, 232, 249, 0.12)"),
  }),
}

local blocks = {}
for _, css_rule in ipairs(rules) do
  blocks[#blocks + 1] = render_rule(css_rule)
end

local css = table.concat(blocks, "\n\n") .. "\n"
local output_path = arg[1] or "App.css"

local file, err = io.open(output_path, "w")
if not file then
  io.stderr:write("Fehler beim Öffnen von " .. output_path .. ": " .. tostring(err) .. "\n")
  os.exit(1)
end

file:write(css)
file:close()
