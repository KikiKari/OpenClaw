#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "1e9756102ba6a1290602a4fa18f8c8a9ce0296fca2f31e4139bd8725ebcfbff9", "source_sha256": "ba25e0062f053531eb81db51a723bac0eba81b1baba5991a6851f1aeb7114dd7", "target_language": "lua"}
-- vision-check.html — portiert nach lua
-- Quelle: html, Manager: vision-check.html
-- Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

local output_path = arg[1]
local input_path = arg[2] or "vision-check.html"

if not output_path then
  io.stderr:write("Verwendung: lua vision-check.lua <Ausgabedatei> [Quelldatei]\n")
  os.exit(2)
end

local input, input_error = io.open(input_path, "rb")
if not input then
  io.stderr:write("Quelldatei kann nicht geöffnet werden: " .. tostring(input_error) .. "\n")
  os.exit(1)
end

local source = input:read("*a")
input:close()

local void_elements = {
  area = true, base = true, br = true, col = true, embed = true,
  hr = true, img = true, input = true, link = true, meta = true,
  param = true, source = true, track = true, wbr = true
}

local function find_tag_end(text, start_at)
  local quote = nil
  local i = start_at

  while i <= #text do
    local char = text:sub(i, i)
    if quote then
      if char == quote then
        quote = nil
      end
    elseif char == '"' or char == "'" then
      quote = char
    elseif char == ">" then
      return i
    end
    i = i + 1
  end

  return nil
end

local function append_child(parent, child)
  parent.children[#parent.children + 1] = child
end

local root = { kind = "root", children = {} }
local stack = { root }
local position = 1

while position <= #source do
  local current = stack[#stack]
  local next_tag = source:find("<", position, true)

  if not next_tag then
    append_child(current, {
      kind = "text",
      value = source:sub(position)
    })
    break
  end

  if next_tag > position then
    append_child(current, {
      kind = "text",
      value = source:sub(position, next_tag - 1)
    })
  end

  if source:sub(next_tag, next_tag + 3) == "<!--" then
    local comment_end = source:find("-->", next_tag + 4, true)
    if not comment_end then
      io.stderr:write("Nicht abgeschlossener HTML-Kommentar\n")
      os.exit(1)
    end

    append_child(current, {
      kind = "literal",
      value = source:sub(next_tag, comment_end + 2)
    })
    position = comment_end + 3
  else
    local tag_end = find_tag_end(source, next_tag + 1)
    if not tag_end then
      io.stderr:write("Nicht abgeschlossenes HTML-Tag\n")
      os.exit(1)
    end

    local raw_tag = source:sub(next_tag, tag_end)
    local closing_name = raw_tag:match("^</%s*([%w:_%-]+)")
    local opening_name = raw_tag:match("^<%s*([%w:_%-]+)")
    local lower_name = opening_name and opening_name:lower() or nil

    if closing_name then
      local expected = closing_name:lower()
      local found = false

      for i = #stack, 2, -1 do
        local node = stack[i]
        if node.name == expected then
          node.close_tag = raw_tag
          while #stack >= i do
            table.remove(stack)
          end
          found = true
          break
        end
      end

      if not found then
        append_child(current, {
          kind = "literal",
          value = raw_tag
        })
      end

      position = tag_end + 1
    elseif opening_name then
      local self_closing = raw_tag:match("/%s*>$") ~= nil
      local node = {
        kind = "element",
        name = lower_name,
        open_tag = raw_tag,
        close_tag = "",
        children = {}
      }

      append_child(current, node)
      position = tag_end + 1

      if lower_name == "script" or lower_name == "style" then
        local closing_start = source:lower():find("</" .. lower_name, position, true)
        if closing_start then
          if closing_start > position then
            append_child(node, {
              kind = "text",
              value = source:sub(position, closing_start - 1)
            })
          end
          local closing_end = find_tag_end(source, closing_start + 2)
          if not closing_end then
            io.stderr:write("Nicht abgeschlossenes </" .. lower_name .. ">-Tag\n")
            os.exit(1)
          end
          node.close_tag = source:sub(closing_start, closing_end)
          position = closing_end + 1
        else
          if position <= #source then
            append_child(node, {
              kind = "text",
              value = source:sub(position)
            })
          end
          position = #source + 1
        end
      elseif not self_closing and not void_elements[lower_name] then
        stack[#stack + 1] = node
      end
    else
      append_child(current, {
        kind = "literal",
        value = raw_tag
      })
      position = tag_end + 1
    end
  end
end

local function render(node, chunks)
  if node.kind == "root" then
    for _, child in ipairs(node.children) do
      render(child, chunks)
    end
  elseif node.kind == "text" or node.kind == "literal" then
    chunks[#chunks + 1] = node.value
  elseif node.kind == "element" then
    chunks[#chunks + 1] = node.open_tag
    for _, child in ipairs(node.children) do
      render(child, chunks)
    end
    chunks[#chunks + 1] = node.close_tag
  end
end

local chunks = {}
render(root, chunks)

local output, output_error = io.open(output_path, "wb")
if not output then
  io.stderr:write("Ausgabedatei kann nicht geöffnet werden: " .. tostring(output_error) .. "\n")
  os.exit(1)
end

local success, write_error = output:write(table.concat(chunks))
if not success then
  output:close()
  io.stderr:write("Schreiben fehlgeschlagen: " .. tostring(write_error) .. "\n")
  os.exit(1)
end

local close_success, close_error = output:close()
if not close_success then
  io.stderr:write("Schließen der Ausgabedatei fehlgeschlagen: " .. tostring(close_error) .. "\n")
  os.exit(1)
end
