#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "aceb29b3b8e5ad282a571fa6576282923d4703bb5a47bdc81c3984a53a3b599d", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "lua"}
-- gateway-styles.css — portiert nach lua
-- Quelle: css, OpenClaw@main:examples/gateway-styles.css
-- Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

-- OpenClaw Gateway Dashboard

local lines = {}

local function emit(s) lines[#lines + 1] = s end
local function blank() lines[#lines + 1] = "" end

-- Eine Regel erzeugen: Selektor + Deklarationen.
-- compact = einzeilig, pad = Selektor auf Spaltenbreite auffuellen.
local function rule(selector, decls, compact, pad)
  if pad and #selector < pad then
    selector = selector .. string.rep(" ", pad - #selector)
  end
  if compact then
    local parts = {}
    for i = 1, #decls do
      parts[i] = decls[i][1] .. ": " .. decls[i][2] .. ";"
    end
    emit(selector .. " { " .. table.concat(parts, " ") .. " }")
  else
    emit(selector .. " {")
    for i = 1, #decls do
      emit("  " .. decls[i][1] .. ": " .. decls[i][2] .. ";")
    end
    emit("}")
  end
end

-- Der :root-Block mit ausgerichteten Custom Properties.
local function root_block(vars)
  emit(":root {")
  for i = 1, #vars do
    local head = "--" .. vars[i][1] .. ":"
    local pad = 12 - #head
    if pad < 0 then pad = 0 end
    emit("  " .. head .. string.rep(" ", pad) .. vars[i][2] .. ";")
  end
  emit("}")
end

local theme = {
  { "bg",      "#0d1117" },
  { "surface", "#161b22" },
  { "border",  "#30363d" },
  { "text",    "#e6edf3" },
  { "muted",   "#8b949e" },
  { "green",   "#3fb950" },
  { "yellow",  "#d29922" },
  { "red",     "#f85149" },
  { "accent",  "#58a6ff" },
}

local function v(name) return "var(--" .. name .. ")" end

emit("/* OpenClaw Gateway Dashboard */")
blank()

rule("*, *::before, *::after", {
  { "box-sizing", "border-box" },
  { "margin", "0" },
  { "padding", "0" },
}, true)
blank()

root_block(theme)
blank()

rule("body", {
  { "background", v("bg") },
  { "color", v("text") },
  { "font-family", '-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif' },
  { "min-height", "100vh" },
})
blank()

rule("header", {
  { "display", "flex" },
  { "align-items", "center" },
  { "gap", "1rem" },
  { "padding", "1.25rem 2rem" },
  { "border-bottom", "1px solid " .. v("border") },
  { "background", v("surface") },
})
blank()

rule("header h1", {
  { "font-size", "1.25rem" },
  { "color", v("accent") },
}, true)
blank()

rule(".badge", {
  { "padding", ".25rem .75rem" },
  { "border-radius", "999px" },
  { "font-size", ".75rem" },
  { "font-weight", "600" },
  { "background", v("border") },
  { "color", v("muted") },
})
rule(".badge.ok", {
  { "background", "#1a3a2a" },
  { "color", v("green") },
}, true, 12)
rule(".badge.warn", {
  { "background", "#3a2e0a" },
  { "color", v("yellow") },
}, true, 12)
rule(".badge.error", {
  { "background", "#3a1010" },
  { "color", v("red") },
}, true, 12)
blank()

rule("main", {
  { "padding", "2rem" },
  { "max-width", "960px" },
  { "margin", "0 auto" },
}, true)
blank()

rule(".grid", {
  { "display", "grid" },
  { "grid-template-columns", "repeat(auto-fit, minmax(260px, 1fr))" },
  { "gap", "1rem" },
  { "margin-bottom", "2rem" },
})
blank()

rule(".card", {
  { "background", v("surface") },
  { "border", "1px solid " .. v("border") },
  { "border-radius", "8px" },
  { "padding", "1.25rem" },
  { "position", "relative" },
})
blank()

rule(".card h2", {
  { "font-size", "1rem" },
  { "margin-bottom", ".25rem" },
}, true, 10)
rule(".card .endpoint", {
  { "font-size", ".8rem" },
  { "color", v("muted") },
}, true)
blank()

rule(".status-dot", {
  { "position", "absolute" },
  { "top", "1.25rem" },
  { "right", "1.25rem" },
  { "width", "10px" },
  { "height", "10px" },
  { "border-radius", "50%" },
  { "background", v("border") },
})
rule(".status-dot.green", {
  { "background", v("green") },
  { "box-shadow", "0 0 6px " .. v("green") },
}, true, 18)
rule(".status-dot.red", {
  { "background", v("red") },
  { "box-shadow", "0 0 6px " .. v("red") },
}, true, 18)
blank()

rule(".metrics h2", {
  { "font-size", "1rem" },
  { "margin-bottom", "1rem" },
}, true)
blank()

rule("table", {
  { "width", "100%" },
  { "border-collapse", "collapse" },
  { "font-size", ".875rem" },
})
rule("th, td", {
  { "padding", ".625rem 1rem" },
  { "text-align", "left" },
  { "border-bottom", "1px solid " .. v("border") },
})
rule("th", {
  { "color", v("muted") },
  { "font-weight", "500" },
}, true)
rule("tr:last-child td", {
  { "border-bottom", "none" },
}, true)

local path = (arg and arg[1]) or "gateway-styles.css"
local fh, err = io.open(path, "w")
if not fh then
  io.stderr:write("Fehler: " .. tostring(err) .. "\n")
  os.exit(1)
end
fh:write(table.concat(lines, "\n") .. "\n")
fh:close()
