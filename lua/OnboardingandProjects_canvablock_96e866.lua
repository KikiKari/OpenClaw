#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "18019dd1f4def14806ac1ec708200d037796141b9d4f8a5734a128f6d4ef2948", "source_sha256": "96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836", "target_language": "lua"}
-- OnboardingandProjects_canvablock.html — portiert nach lua
-- Quelle: html, Manager: OnboardingandProjects_canvablock.html
-- Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

local output_path = arg[1]
local input_path = arg[2] or "OnboardingandProjects_canvablock.html"

if not output_path then
    io.stderr:write("Verwendung: lua generate.lua <Ausgabedatei> [Quelldatei]\n")
    os.exit(1)
end

local input, input_err = io.open(input_path, "rb")
if not input then
    io.stderr:write("Quelldatei konnte nicht geöffnet werden: " .. tostring(input_err) .. "\n")
    os.exit(1)
end

local source = input:read("*a")
input:close()

local lower_source = source:lower()
local position = 1
local void_elements = {
    area = true, base = true, br = true, col = true, embed = true,
    hr = true, img = true, input = true, link = true, meta = true,
    param = true, source = true, track = true, wbr = true
}
local raw_text_elements = {
    script = true, style = true, textarea = true, title = true
}

local function find_tag_end(start)
    local quote
    local i = start

    while i <= #source do
        local ch = source:sub(i, i)
        if quote then
            if ch == quote then
                quote = nil
            end
        elseif ch == '"' or ch == "'" then
            quote = ch
        elseif ch == ">" then
            return i
        end
        i = i + 1
    end

    return #source
end

local function parse_children(parent_tag)
    local children = {}

    while position <= #source do
        if source:sub(position, position + 3) == "<!--" then
            local finish = source:find("-->", position + 4, true)
            if finish then
                children[#children + 1] = {
                    kind = "raw",
                    value = source:sub(position, finish + 2)
                }
                position = finish + 3
            else
                children[#children + 1] = {
                    kind = "raw",
                    value = source:sub(position)
                }
                position = #source + 1
            end
        elseif source:sub(position, position + 1) == "</" then
            local finish = find_tag_end(position + 2)
            local closing = source:sub(position + 2, finish - 1):match("^%s*([%w:_%-%.]+)")
            position = finish + 1

            if closing then
                closing = closing:lower()
                if not parent_tag or closing == parent_tag then
                    return children
                end
            end
        elseif source:sub(position, position) == "<"
            and source:sub(position + 1, position + 1):match("[%a!?]") then

            if source:sub(position, position + 1) == "<!" then
                local finish = find_tag_end(position + 2)
                children[#children + 1] = {
                    kind = "raw",
                    value = source:sub(position, finish)
                }
                position = finish + 1
            elseif source:sub(position, position + 1) == "<?" then
                local finish = find_tag_end(position + 2)
                children[#children + 1] = {
                    kind = "raw",
                    value = source:sub(position, finish)
                }
                position = finish + 1
            else
                local finish = find_tag_end(position + 1)
                local inside = source:sub(position + 1, finish - 1)
                local tag, attr_start = inside:match("^%s*([%w:_%-%.]+)()")
                if not tag then
                    children[#children + 1] = {
                        kind = "text",
                        value = source:sub(position, position)
                    }
                    position = position + 1
                else
                    local attributes = inside:sub(attr_start)
                    local self_closing = attributes:match("/%s*$") ~= nil
                    if self_closing then
                        attributes = attributes:gsub("/%s*$", "")
                    end

                    local node = {
                        kind = "element",
                        tag = tag,
                        tag_lower = tag:lower(),
                        attributes = attributes,
                        children = {},
                        self_closing = self_closing
                    }
                    children[#children + 1] = node
                    position = finish + 1

                    if not self_closing and not void_elements[node.tag_lower] then
                        if raw_text_elements[node.tag_lower] then
                            local close_start = lower_source:find("</" .. node.tag_lower, position, true)
                            if close_start then
                                if close_start > position then
                                    node.children[#node.children + 1] = {
                                        kind = "text",
                                        value = source:sub(position, close_start - 1)
                                    }
                                end
                                position = close_start
                                local close_end = find_tag_end(position + 2)
                                position = close_end + 1
                            else
                                node.children[#node.children + 1] = {
                                    kind = "text",
                                    value = source:sub(position)
                                }
                                position = #source + 1
                            end
                        else
                            node.children = parse_children(node.tag_lower)
                        end
                    end
                end
            end
        else
            local next_tag = source:find("<", position, true)
            local finish = next_tag and (next_tag - 1) or #source
            if finish >= position then
                children[#children + 1] = {
                    kind = "text",
                    value = source:sub(position, finish)
                }
            end
            position = finish + 1
        end
    end

    return children
end

local document = {
    kind = "document",
    children = parse_children(nil)
}

local function serialize(node, out)
    if node.kind == "document" then
        for _, child in ipairs(node.children) do
            serialize(child, out)
        end
    elseif node.kind == "raw" or node.kind == "text" then
        out[#out + 1] = node.value
    elseif node.kind == "element" then
        out[#out + 1] = "<"
        out[#out + 1] = node.tag
        out[#out + 1] = node.attributes
        if node.self_closing then
            out[#out + 1] = "/>"
        else
            out[#out + 1] = ">"
            if not void_elements[node.tag_lower] then
                for _, child in ipairs(node.children) do
                    serialize(child, out)
                end
                out[#out + 1] = "</"
                out[#out + 1] = node.tag
                out[#out + 1] = ">"
            end
        end
    end
end

local output_parts = {}
serialize(document, output_parts)

local output, output_err = io.open(output_path, "wb")
if not output then
    io.stderr:write("Ausgabedatei konnte nicht geöffnet werden: " .. tostring(output_err) .. "\n")
    os.exit(1)
end

local ok, write_err = output:write(table.concat(output_parts))
if not ok then
    output:close()
    io.stderr:write("Dokument konnte nicht geschrieben werden: " .. tostring(write_err) .. "\n")
    os.exit(1)
end

local close_ok, close_err = output:close()
if not close_ok then
    io.stderr:write("Ausgabedatei konnte nicht abgeschlossen werden: " .. tostring(close_err) .. "\n")
    os.exit(1)
end
