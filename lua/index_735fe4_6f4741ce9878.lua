#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "9bdde11c7aaad9d428cbc76d6e57a63e52bbef2edb3bc968b4f94e699d648093", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "lua"}
-- index.html — portiert nach lua
-- Quelle: html, OpenClaw@main:index.html
-- Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

local voidElements = {
  meta = true,
  link = true,
  img = true,
  br = true,
  hr = true,
  input = true,
  area = true,
  base = true,
  col = true,
  embed = true,
  param = true,
  source = true,
  track = true,
  wbr = true,
}

local function renderAttrs(attrs)
  if not attrs or #attrs == 0 then
    return ""
  end
  local parts = {}
  for _, pair in ipairs(attrs) do
    local k, v = pair[1], pair[2]
    if v == true then
      parts[#parts + 1] = k
    elseif v ~= nil and v ~= false then
      local escaped = tostring(v):gsub('"', "&quot;")
      parts[#parts + 1] = k .. '="' .. escaped .. '"'
    end
  end
  return " " .. table.concat(parts, " ")
end

local function renderComment(value, indent)
  if not value:find("\n") then
    return indent .. "<!--" .. value .. "-->"
  end
  local lines = {}
  for line in (value .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = line
  end
  local out = { indent .. "<!--" }
  for _, line in ipairs(lines) do
    out[#out + 1] = indent .. "  " .. line
  end
  out[#out + 1] = indent .. "-->"
  return table.concat(out, "\n")
end

local function renderNode(node, indent)
  indent = indent or ""
  if node.type == "raw" then
    return indent .. node.value
  elseif node.type == "text" then
    return indent .. node.value
  elseif node.type == "comment" then
    return renderComment(node.value, indent)
  elseif node.type == "element" then
    local attrs = renderAttrs(node.attrs)
    local open = indent .. "<" .. node.name .. attrs
    if voidElements[node.name] then
      return open .. " />"
    end
    if not node.children or #node.children == 0 then
      return open .. "></" .. node.name .. ">"
    end
    if #node.children == 1 and node.children[1].type == "text" then
      return open .. ">" .. node.children[1].value .. "</" .. node.name .. ">"
    end
    local lines = { open .. ">" }
    for _, child in ipairs(node.children) do
      lines[#lines + 1] = renderNode(child, indent .. "  ")
    end
    lines[#lines + 1] = indent .. "</" .. node.name .. ">"
    return table.concat(lines, "\n")
  else
    error("unknown node type: " .. tostring(node.type))
  end
end

local doc = {
  { type = "raw", value = "<!DOCTYPE html>" },
  {
    type = "element",
    name = "html",
    attrs = { { "lang", "de" } },
    children = {
      {
        type = "element",
        name = "head",
        children = {
          { type = "element", name = "meta", attrs = { { "charset", "utf-8" } } },
          { type = "element", name = "link", attrs = { { "rel", "icon" }, { "href", "/favicon.ico" } } },
          { type = "element", name = "meta", attrs = { { "name", "viewport" }, { "content", "width=device-width, initial-scale=1" } } },
          { type = "element", name = "meta", attrs = { { "name", "theme-color" }, { "content", "#0b1020" } } },
          {
            type = "element",
            name = "meta",
            attrs = {
              { "name", "description" },
              { "content", "OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch." },
            },
          },
          { type = "element", name = "link", attrs = { { "rel", "apple-touch-icon" }, { "href", "/logo192.png" } } },
          {
            type = "comment",
            value = "manifest.json provides metadata used when your web app is installed on a\nuser's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/",
          },
          { type = "element", name = "link", attrs = { { "rel", "manifest" }, { "href", "/manifest.json" } } },
          {
            type = "element",
            name = "title",
            children = { { type = "text", value = "OpenClaw" } },
          },
        },
      },
      {
        type = "element",
        name = "body",
        children = {
          {
            type = "element",
            name = "noscript",
            children = { { type = "text", value = "You need to enable JavaScript to run this app." } },
          },
          { type = "element", name = "div", attrs = { { "id", "root" } } },
          {
            type = "comment",
            value = "This HTML file is a template.\nIf you open it directly in the browser, you will see an empty page.\n\nYou can add webfonts, meta tags, or analytics to this file.\nThe build step will place the bundled scripts into the <body> tag.\n\nTo begin the development, run `npm start` or `yarn start`.\nTo create a production bundle, use `npm run build` or `yarn build`.",
          },
        },
      },
      {
        type = "element",
        name = "script",
        attrs = { { "type", "module" }, { "src", "/src/index.jsx" } },
      },
    },
  },
}

local lines = {}
for _, node in ipairs(doc) do
  lines[#lines + 1] = renderNode(node, "")
end
local output = table.concat(lines, "\n") .. "\n"

local filename = arg[1] or "index.html"
local f, err = io.open(filename, "w")
if not f then
  io.stderr:write("Fehler: " .. tostring(err) .. "\n")
  os.exit(1)
end
f:write(output)
f:close()
