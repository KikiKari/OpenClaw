#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "00b157784df8f06a14e65019998aa420d16f145f75793f904f7341d03b50e0cc", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "lua"}
-- components.css — portiert nach lua
-- Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/components.css
-- Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

local function fail(message)
  io.stderr:write(message, "\n")
  os.exit(1)
end

local output_path = arg[1]
local input_path = arg[2] or "components.css"

if not output_path then
  fail("Verwendung: lua generate.lua <Ausgabedatei> [Eingabedatei]")
end

local input, input_error = io.open(input_path, "rb")
if not input then
  fail("Eingabedatei kann nicht geöffnet werden: " .. tostring(input_error))
end

local css = input:read("*a")
input:close()

local function trim(value)
  return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function skip_space(text, position)
  local _, finish = text:find("^%s*", position)
  return (finish or position - 1) + 1
end

local function scan_until_delimiter(text, position, delimiters)
  local depth = 0
  local quote = nil
  local escaped = false
  local index = position

  while index <= #text do
    local char = text:sub(index, index)

    if quote then
      if escaped then
        escaped = false
      elseif char == "\\" then
        escaped = true
      elseif char == quote then
        quote = nil
      end
      index = index + 1
    elseif char == "'" or char == '"' then
      quote = char
      index = index + 1
    elseif char == "/" and text:sub(index, index + 1) == "/*" then
      local comment_end = text:find("*/", index + 2, true)
      if not comment_end then
        error("Nicht abgeschlossener CSS-Kommentar")
      end
      index = comment_end + 2
    elseif char == "(" then
      depth = depth + 1
      index = index + 1
    elseif char == ")" then
      depth = math.max(0, depth - 1)
      index = index + 1
    elseif depth == 0 and delimiters[char] then
      return text:sub(position, index - 1), char, index
    else
      index = index + 1
    end
  end

  return text:sub(position), nil, #text + 1
end

local function parse_declarations(block)
  local declarations = {}
  local position = 1

  while position <= #block do
    position = skip_space(block, position)
    if position > #block then
      break
    end

    local part, delimiter, next_position =
      scan_until_delimiter(block, position, { [";"] = true, ["}"] = true })

    part = trim(part)
    if part ~= "" then
      local quote = nil
      local escaped = false
      local depth = 0
      local colon = nil

      for index = 1, #part do
        local char = part:sub(index, index)
        if quote then
          if escaped then
            escaped = false
          elseif char == "\\" then
            escaped = true
          elseif char == quote then
            quote = nil
          end
        elseif char == "'" or char == '"' then
          quote = char
        elseif char == "(" then
          depth = depth + 1
        elseif char == ")" then
          depth = math.max(0, depth - 1)
        elseif char == ":" and depth == 0 then
          colon = index
          break
        end
      end

      if not colon then
        error("Ungültige CSS-Deklaration: " .. part)
      end

      declarations[#declarations + 1] = {
        property = trim(part:sub(1, colon - 1)),
        value = trim(part:sub(colon + 1))
      }
    end

    if delimiter == "}" then
      error("Unerwartete schließende Klammer in CSS-Deklarationen")
    end
    position = next_position
  end

  return declarations
end

local function parse_nodes(text, position, nested)
  local nodes = {}
  position = position or 1

  while position <= #text do
    position = skip_space(text, position)
    if position > #text then
      break
    end

    if text:sub(position, position + 1) == "/*" then
      local comment_end = text:find("*/", position + 2, true)
      if not comment_end then
        error("Nicht abgeschlossener CSS-Kommentar")
      end
      nodes[#nodes + 1] = {
        kind = "comment",
        value = text:sub(position, comment_end + 1)
      }
      position = comment_end + 2
    elseif text:sub(position, position) == "}" then
      if not nested then
        error("Unerwartete schließende CSS-Klammer")
      end
      return nodes, position + 1
    else
      local prelude, delimiter, delimiter_position =
        scan_until_delimiter(text, position, {
          ["{"] = true,
          [";"] = true,
          ["}"] = true
        })

      prelude = trim(prelude)

      if delimiter == ";" then
        if prelude ~= "" then
          nodes[#nodes + 1] = { kind = "statement", value = prelude }
        end
        position = delimiter_position + 1
      elseif delimiter == "{" then
        if prelude == "" then
          error("CSS-Regel ohne Selektor oder At-Regel")
        end

        local body_start = delimiter_position + 1
        if prelude:sub(1, 1) == "@" then
          local children, next_position = parse_nodes(text, body_start, true)
          nodes[#nodes + 1] = {
            kind = "group",
            prelude = prelude,
            children = children
          }
          position = next_position
        else
          local block_end = body_start
          local depth = 1
          local quote = nil
          local escaped = false

          while block_end <= #text and depth > 0 do
            local char = text:sub(block_end, block_end)
            if quote then
              if escaped then
                escaped = false
              elseif char == "\\" then
                escaped = true
              elseif char == quote then
                quote = nil
              end
              block_end = block_end + 1
            elseif char == "'" or char == '"' then
              quote = char
              block_end = block_end + 1
            elseif char == "/" and text:sub(block_end, block_end + 1) == "/*" then
              local comment_end = text:find("*/", block_end + 2, true)
              if not comment_end then
                error("Nicht abgeschlossener CSS-Kommentar")
              end
              block_end = comment_end + 2
            elseif char == "{" then
              depth = depth + 1
              block_end = block_end + 1
            elseif char == "}" then
              depth = depth - 1
              if depth > 0 then
                block_end = block_end + 1
              end
            else
              block_end = block_end + 1
            end
          end

          if depth ~= 0 then
            error("Nicht abgeschlossener CSS-Regelblock: " .. prelude)
          end

          local block = text:sub(body_start, block_end - 1)
          nodes[#nodes + 1] = {
            kind = "rule",
            selector = prelude,
            declarations = parse_declarations(block)
          }
          position = block_end + 1
        end
      elseif delimiter == "}" then
        if not nested then
          error("Unerwartete schließende CSS-Klammer")
        end
        return nodes, delimiter_position
      else
        if prelude ~= "" then
          error("CSS-Eintrag ohne abschließendes Semikolon: " .. prelude)
        end
        break
      end
    end
  end

  if nested then
    error("Nicht abgeschlossener CSS-At-Regelblock")
  end

  return nodes, position
end

local function render_nodes(nodes, indentation)
  local lines = {}
  local pad = string.rep("  ", indentation)

  for _, node in ipairs(nodes) do
    if node.kind == "comment" then
      lines[#lines + 1] = pad .. node.value
    elseif node.kind == "statement" then
      lines[#lines + 1] = pad .. node.value .. ";"
    elseif node.kind == "rule" then
      lines[#lines + 1] = pad .. node.selector .. " {"
      for _, declaration in ipairs(node.declarations) do
        lines[#lines + 1] = string.rep("  ", indentation + 1)
          .. declaration.property .. ": " .. declaration.value .. ";"
      end
      lines[#lines + 1] = pad .. "}"
    elseif node.kind == "group" then
      lines[#lines + 1] = pad .. node.prelude .. " {"
      local child_lines = render_nodes(node.children, indentation + 1)
      for _, line in ipairs(child_lines) do
        lines[#lines + 1] = line
      end
      lines[#lines + 1] = pad .. "}"
    end
  end

  return lines
end

local ok, document = pcall(function()
  local nodes = parse_nodes(css, 1, false)
  return table.concat(render_nodes(nodes, 0), "\n") .. "\n"
end)

if not ok then
  fail("CSS konnte nicht strukturell verarbeitet werden: " .. tostring(document))
end

local output, output_error = io.open(output_path, "wb")
if not output then
  fail("Ausgabedatei kann nicht geöffnet werden: " .. tostring(output_error))
end

local written, write_error = output:write(document)
if not written then
  output:close()
  fail("Ausgabedatei konnte nicht geschrieben werden: " .. tostring(write_error))
end

local closed, close_error = output:close()
if not closed then
  fail("Ausgabedatei konnte nicht geschlossen werden: " .. tostring(close_error))
end
