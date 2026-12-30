#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "ce9ac0a40009bf32bc9d084e1aa6eca93cad4b7f323bbd5abba8faf1f1ba58c3", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "lua"}
-- template.html — portiert nach lua
-- Quelle: html, workspace@local:skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
-- auch in: openclaw-css@local:workspace/skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
-- Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

local function element(tag, attrs, children)
  return {
    kind = "element",
    tag = tag,
    attrs = attrs or {},
    children = children or {},
  }
end

local function text(value)
  return { kind = "text", value = value }
end

local function raw(value)
  return { kind = "raw", value = value }
end

local function comment(value)
  return { kind = "comment", value = value }
end

local function escape_text(value)
  return value:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
end

local function escape_attr(value)
  return escape_text(value):gsub('"', "&quot;")
end

local void_tags = {
  area = true,
  base = true,
  br = true,
  col = true,
  embed = true,
  hr = true,
  img = true,
  input = true,
  link = true,
  meta = true,
  param = true,
  source = true,
  track = true,
  wbr = true,
}

local function render(node, depth)
  local indent = string.rep("  ", depth)

  if node.kind == "text" then
    return indent .. escape_text(node.value)
  elseif node.kind == "raw" then
    return indent .. node.value
  elseif node.kind == "comment" then
    return indent .. "<!-- " .. node.value .. " -->"
  end

  local attrs = {}
  for _, attr in ipairs(node.attrs) do
    attrs[#attrs + 1] = attr[1] .. '="' .. escape_attr(attr[2]) .. '"'
  end

  local opening = "<" .. node.tag
  if #attrs > 0 then
    opening = opening .. " " .. table.concat(attrs, " ")
  end

  if void_tags[node.tag] then
    return indent .. opening .. " />"
  end

  opening = opening .. ">"
  if #node.children == 0 then
    return indent .. opening .. "</" .. node.tag .. ">"
  end

  local inline = true
  for _, child in ipairs(node.children) do
    if child.kind ~= "text" and child.kind ~= "raw" then
      inline = false
      break
    end
  end

  if inline then
    local contents = {}
    for _, child in ipairs(node.children) do
      if child.kind == "text" then
        contents[#contents + 1] = escape_text(child.value)
      else
        contents[#contents + 1] = child.value
      end
    end
    return indent .. opening .. table.concat(contents) .. "</" .. node.tag .. ">"
  end

  local lines = { indent .. opening }
  for _, child in ipairs(node.children) do
    lines[#lines + 1] = render(child, depth + 1)
  end
  lines[#lines + 1] = indent .. "</" .. node.tag .. ">"
  return table.concat(lines, "\n")
end

local document = {
  element("html", { { "lang", "en" } }, {
    element("head", {}, {
      element("meta", { { "charset", "UTF-8" } }),
      element("meta", {
        { "name", "viewport" },
        { "content", "width=device-width, initial-scale=1.0" },
      }),
      element("title", {}, { text("Session Export") }),
      element("style", {}, { raw("\n      {{CSS}}\n    ") }),
    }),
    element("body", {}, {
      element("button", {
        { "id", "hamburger" },
        { "title", "Open sidebar" },
      }, {
        element("svg", {
          { "width", "14" },
          { "height", "14" },
          { "viewBox", "0 0 24 24" },
          { "fill", "currentColor" },
          { "stroke", "none" },
        }, {
          element("circle", {
            { "cx", "6" },
            { "cy", "6" },
            { "r", "2.5" },
          }),
          element("circle", {
            { "cx", "6" },
            { "cy", "18" },
            { "r", "2.5" },
          }),
          element("circle", {
            { "cx", "18" },
            { "cy", "12" },
            { "r", "2.5" },
          }),
          element("rect", {
            { "x", "5" },
            { "y", "6" },
            { "width", "2" },
            { "height", "12" },
          }),
          element("path", {
            { "d", "M6 12h10c1 0 2 0 2-2V8" },
          }),
        }),
      }),
      element("div", { { "id", "sidebar-overlay" } }),
      element("div", { { "id", "app" } }, {
        element("aside", { { "id", "sidebar" } }, {
          element("div", { { "class", "sidebar-header" } }, {
            element("div", { { "class", "sidebar-controls" } }, {
              element("input", {
                { "type", "text" },
                { "class", "sidebar-search" },
                { "id", "tree-search" },
                { "placeholder", "Search..." },
              }),
            }),
            element("div", { { "class", "sidebar-filters" } }, {
              element("button", {
                { "class", "filter-btn active" },
                { "data-filter", "default" },
                { "title", "Hide settings entries" },
              }, { text("Default") }),
              element("button", {
                { "class", "filter-btn" },
                { "data-filter", "no-tools" },
                { "title", "Default minus tool results" },
              }, { text("No-tools") }),
              element("button", {
                { "class", "filter-btn" },
                { "data-filter", "user-only" },
                { "title", "Only user messages" },
              }, { text("User") }),
              element("button", {
                { "class", "filter-btn" },
                { "data-filter", "labeled-only" },
                { "title", "Only labeled entries" },
              }, { text("Labeled") }),
              element("button", {
                { "class", "filter-btn" },
                { "data-filter", "all" },
                { "title", "Show everything" },
              }, { text("All") }),
              element("button", {
                { "class", "sidebar-close" },
                { "id", "sidebar-close" },
                { "title", "Close" },
              }, { text("✕") }),
            }),
          }),
          element("div", {
            { "class", "tree-container" },
            { "id", "tree-container" },
          }),
          element("div", {
            { "class", "tree-status" },
            { "id", "tree-status" },
          }),
        }),
        element("main", { { "id", "content" } }, {
          element("div", { { "id", "header-container" } }),
          element("div", { { "id", "messages" } }),
        }),
        element("div", {
          { "id", "image-modal" },
          { "class", "image-modal" },
        }, {
          element("img", {
            { "id", "modal-image" },
            { "src", "" },
            { "alt", "" },
          }),
        }),
      }),
      element("script", {
        { "id", "session-data" },
        { "type", "application/json" },
      }, { raw("\n      {{SESSION_DATA}}\n    ") }),
      comment("Vendored libraries"),
      element("script", {}, {
        raw("\n      {\n        {\n          MARKED_JS;\n        }\n      }\n    "),
      }),
      comment("highlight.js"),
      element("script", {}, {
        raw("\n      {\n        {\n          HIGHLIGHT_JS;\n        }\n      }\n    "),
      }),
      comment("Main application code"),
      element("script", {}, {
        raw("\n      {\n        {\n          JS;\n        }\n      }\n    "),
      }),
    }),
  }),
}

local output_path = arg and arg[1]
if not output_path or output_path == "" then
  io.stderr:write("Usage: lua template.lua <output-file>\n")
  os.exit(1)
end

local file, err = io.open(output_path, "wb")
if not file then
  io.stderr:write("Could not open output file: " .. tostring(err) .. "\n")
  os.exit(1)
end

local html = "<!doctype html>\n" .. render(document[1], 0) .. "\n"
local ok, write_err = file:write(html)
local close_ok, close_err = file:close()

if not ok then
  io.stderr:write("Could not write output file: " .. tostring(write_err) .. "\n")
  os.exit(1)
end

if not close_ok then
  io.stderr:write("Could not close output file: " .. tostring(close_err) .. "\n")
  os.exit(1)
end
