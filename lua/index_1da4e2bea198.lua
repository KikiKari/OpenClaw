#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "6f6abca8ed0a3410bb9279aea59ed11beca3da406b514aff2b35a95cedaee1df", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "lua"}
-- index.css — portiert nach lua
-- Quelle: css, OpenClaw@main:src/index.css
-- Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

local rules = {
  {
    selector = "body",
    declarations = {
      { property = "margin", value = "0" },
      {
        property = "font-family",
        value = {
          "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',",
          "    'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',",
          "    sans-serif"
        }
      },
      { property = "-webkit-font-smoothing", value = "antialiased" },
      { property = "-moz-osx-font-smoothing", value = "grayscale" }
    }
  },
  {
    selector = "code",
    declarations = {
      {
        property = "font-family",
        value = {
          "source-code-pro, Menlo, Monaco, Consolas, 'Courier New',",
          "    monospace"
        }
      }
    }
  }
}

local function render(rules)
  local out = {}

  for _, rule in ipairs(rules) do
    out[#out + 1] = rule.selector .. " {\n"

    for _, declaration in ipairs(rule.declarations) do
      local value = declaration.value
      if type(value) == "table" then
        value = table.concat(value, "\n")
      end
      out[#out + 1] = "  " .. declaration.property .. ": " .. value .. ";\n"
    end

    out[#out + 1] = "}\n\n"
  end

  return table.concat(out)
end

local path = arg[1]
if not path then
  io.stderr:write("Usage: " .. (arg[0] or "index.lua") .. " <output-file>\n")
  os.exit(1)
end

local file, err = io.open(path, "w")
if not file then
  io.stderr:write("Cannot open " .. path .. ": " .. tostring(err) .. "\n")
  os.exit(1)
end

file:write(render(rules))
file:close()
