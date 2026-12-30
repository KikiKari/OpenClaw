#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "c8e506667711d1b1ecd7006da86a6a3a92677509c551b1550286905d4aa96008", "source_sha256": "1a6f547024d44aa1c6ef7cfac921644043b72e7b828735a3abcdb0a2832faa79", "target_language": "lua"}
-- text.css — portiert nach lua
-- Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/text.css
-- Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

local nodes = {}

local function add_rule(selector, declarations)
  nodes[#nodes + 1] = {
    type = "rule",
    selector = selector,
    declarations = declarations,
  }
end

local function add_comment(lines)
  nodes[#nodes + 1] = {
    type = "comment",
    lines = lines,
  }
end

local function add_media(condition, children)
  nodes[#nodes + 1] = {
    type = "media",
    condition = condition,
    children = children,
  }
end

add_comment({
  "=============================================",
  "   CHAT TEXT STYLING",
  "   =============================================",
})

add_rule(".chat-thinking", {
  {"margin-bottom", "10px"},
  {"padding", "10px 12px"},
  {"border-radius", "var(--radius-md)"},
  {"border", "1px dashed rgba(255, 255, 255, 0.18)"},
  {"background", "rgba(255, 255, 255, 0.04)"},
  {"color", "var(--muted)"},
  {"font-size", "12px"},
  {"line-height", "1.4"},
})

add_rule(':root[data-theme-mode="light"] .chat-thinking', {
  {"border-color", "rgba(16, 24, 40, 0.25)"},
  {"background", "rgba(16, 24, 40, 0.04)"},
})

add_rule(".chat-text", {
  {"font-size", "14px"},
  {"line-height", "1.5"},
  {"word-wrap", "break-word"},
  {"overflow-wrap", "break-word"},
})

add_rule(".chat-text :where(p, ul, ol, pre, blockquote, table)", {
  {"margin", "0"},
})

add_rule(".chat-text :where(p + p, p + ul, p + ol, p + pre, p + blockquote)", {
  {"margin-top", "0.75em"},
})

add_rule(".chat-text :where(ul, ol)", {
  {"padding-left", "1.5em"},
})

add_rule(".chat-text :where(li + li)", {
  {"margin-top", "0.25em"},
})

add_rule(".chat-text :where(a)", {
  {"color", "var(--accent)"},
  {"text-decoration", "underline"},
  {"text-underline-offset", "2px"},
})

add_rule(".chat-text :where(a:hover)", {
  {"opacity", "0.8"},
})

add_rule(".chat-text :where(code)", {
  {"font-family", "var(--mono)"},
  {"font-size", "0.9em"},
})

add_rule(".chat-text :where(.markdown-inline-image)", {
  {"display", "block"},
  {"max-width", "min(100%, 420px)"},
  {"max-height", "320px"},
  {"width", "auto"},
  {"height", "auto"},
  {"margin-top", "0.75em"},
  {"border", "1px solid var(--border)"},
  {"border-radius", "var(--radius-md)"},
  {"background", "color-mix(in srgb, var(--secondary) 70%, transparent)"},
  {"object-fit", "contain"},
})

add_rule(".chat-text :where(:not(pre) > code)", {
  {"background", "rgba(0, 0, 0, 0.15)"},
  {"padding", "0.15em 0.4em"},
  {"border-radius", "var(--radius-sm)"},
  {"overflow-wrap", "normal"},
  {"word-break", "keep-all"},
})

add_rule(".chat-text :where(pre)", {
  {"background", "rgba(0, 0, 0, 0.15)"},
  {"border-radius", "var(--radius-sm)"},
  {"padding", "10px 12px"},
  {"overflow-x", "auto"},
})

add_rule(".chat-text :where(pre code)", {
  {"background", "none"},
  {"padding", "0"},
})

add_rule(".chat-text :where(blockquote)", {
  {"border-left", "3px solid var(--border-strong)"},
  {"padding-left", "12px"},
  {"margin-left", "0"},
  {"color", "var(--muted)"},
  {"background", "rgba(255, 255, 255, 0.02)"},
  {"padding", "8px 12px"},
  {"border-radius", "0 var(--radius-sm) var(--radius-sm) 0"},
})

add_rule(".chat-text :where(blockquote blockquote)", {
  {"margin-top", "8px"},
  {"border-left-color", "var(--border-hover)"},
  {"background", "rgba(255, 255, 255, 0.03)"},
})

add_rule(".chat-text :where(blockquote blockquote blockquote)", {
  {"border-left-color", "var(--muted-strong)"},
  {"background", "rgba(255, 255, 255, 0.04)"},
})

add_rule(':root[data-theme-mode="light"] .chat-text :where(blockquote)', {
  {"background", "rgba(0, 0, 0, 0.03)"},
})

add_rule(':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote)', {
  {"background", "rgba(0, 0, 0, 0.05)"},
})

add_rule(':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote blockquote)', {
  {"background", "rgba(0, 0, 0, 0.04)"},
})

add_rule(':root[data-theme-mode="light"] .chat-text :where(:not(pre) > code)', {
  {"background", "rgba(0, 0, 0, 0.08)"},
  {"border", "1px solid rgba(0, 0, 0, 0.1)"},
})

add_rule(':root[data-theme-mode="light"] .chat-text :where(pre)', {
  {"background", "rgba(0, 0, 0, 0.05)"},
  {"border", "1px solid rgba(0, 0, 0, 0.1)"},
})

add_rule(".chat-text :where(hr)", {
  {"border", "none"},
  {"border-top", "1px solid var(--border)"},
  {"margin", "1em 0"},
})

add_comment({
  "=============================================",
  "   RTL (Right-to-Left) SUPPORT",
  "   =============================================",
})

add_rule('.chat-text[dir="rtl"]', {
  {"text-align", "right"},
})

add_rule('.chat-text[dir="rtl"] :where(ul, ol)', {
  {"padding-left", "0"},
  {"padding-right", "1.5em"},
})

add_rule('.chat-text[dir="rtl"] :where(blockquote)', {
  {"border-left", "none"},
  {"border-right", "3px solid var(--border)"},
  {"padding-left", "0"},
  {"padding-right", "1em"},
})

add_media("(max-width: 640px)", {
  {
    type = "rule",
    selector = ".chat-text :where(pre)",
    declarations = {
      {"padding", "8px 10px"},
      {"font-size", "12px"},
      {"border-radius", "var(--radius-sm)"},
    },
  },
  {
    type = "rule",
    selector = ".chat-text :where(.markdown-inline-image)",
    declarations = {
      {"max-width", "100%"},
      {"max-height", "240px"},
    },
  },
  {
    type = "rule",
    selector = ".chat-text :where(blockquote)",
    declarations = {
      {"padding", "6px 10px"},
    },
  },
})

local output = {}

local function append(line)
  output[#output + 1] = line
end

local function render_nodes(items, level)
  local indent = string.rep("  ", level)

  for index, node in ipairs(items) do
    if index > 1 then
      append("")
    end

    if node.type == "comment" then
      append(indent .. "/* " .. node.lines[1])
      for line_index = 2, #node.lines do
        append(indent .. node.lines[line_index])
      end
      append(indent .. node.lines[#node.lines] .. " */")
    elseif node.type == "rule" then
      append(indent .. node.selector .. " {")
      for _, declaration in ipairs(node.declarations) do
        append(indent .. "  " .. declaration[1] .. ": " .. declaration[2] .. ";")
      end
      append(indent .. "}")
    elseif node.type == "media" then
      append(indent .. "@media " .. node.condition .. " {")
      render_nodes(node.children, level + 1)
      append(indent .. "}")
    end
  end
end

render_nodes(nodes, 0)

local path = arg[1]
if not path or path == "" then
  io.stderr:write("Usage: lua text.lua <output-file>\n")
  os.exit(1)
end

local file, open_error = io.open(path, "w")
if not file then
  io.stderr:write("Cannot open output file: " .. tostring(open_error) .. "\n")
  os.exit(1)
end

file:write(table.concat(output, "\n"), "\n")
file:close()
