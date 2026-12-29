#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "e1cf3b0339052c847c362852f127d96bf34da02d0b3e2d98b95aa5831c35dcec", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "lua"}
-- check_nodes.py — portiert nach lua
-- Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
-- Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

-- Node-Status Checker - Prüft Verfügbarkeit aller Nodes

local json = require("cjson")
local io = io
local os = os
local string = string
local table = table
local pairs = pairs
local ipairs = ipairs
local tonumber = tonumber
local tostring = tostring
local type = type
local assert = assert
local pcall = pcall
local math = math

-- Node-Konfiguration (sollte aus config file geladen werden)
local NODES = {
    node1 = { always_available = true, capacity = "medium", priority = 3, description = "Gateway" },
    node2 = { always_available = false, capacity = "high", priority = 1, description = "ARM Server" },
    node3 = { always_available = false, capacity = "medium", priority = 4, description = "AMD Server" },
    node4 = { always_available = false, capacity = "low", priority = 5, device = "Redmi Note 11S" },
    node5 = { always_available = false, capacity = "high", priority = 2, device = "openclaw-node5-abstractions (Lenovo)" },
    node6 = { always_available = false, device = "Lenovo (Docker)" },
}

local NODE_NAMES = {
    node2 = { "openclaw-node2", "arm64-node", "v2202604104722449961", "v2202604104722449961.taild25fea.ts.net", "100.82.198.122" },
    node3 = { "openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125" },
    node4 = { "openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39" },
    node5 = { "openclaw-node5-abstractions", "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202" },
    node6 = { "openclaw-node6" },
}

local function fetch_node_status()
    -- Return mapped OpenClaw connection states; nil indicates lookup failure.
    local handle = io.popen("openclaw nodes status --json 2>/dev/null", "r")
    if not handle then
        return nil
    end

    local output = handle:read("*a")
    handle:close()

    if not output or output == "" then
        return nil
    end

    local success, payload = pcall(json.decode, output)
    if not success or type(payload) ~= "table" or type(payload.nodes) ~= "table" then
        return nil
    end

    local states = {}
    for node in pairs(NODE_NAMES) do
        states[node] = false
    end

    for _, item in ipairs(payload.nodes) do
        if type(item) == "table" then
            local names = {}
            for _, key in ipairs({ "displayName", "nodeId", "remoteIp" }) do
                local val = item[key]
                if val then
                    names[string.lower(tostring(val))] = true
                end
            end

            for node, aliases in pairs(NODE_NAMES) do
                for _, alias in ipairs(aliases) do
                    if names[string.lower(alias)] and item.connected == true then
                        states[node] = true
                        break
                    end
                end
            end
        end
    end

    states.node1 = true -- successful Gateway status request
    return states
end

local function check_node_status(node_id, states)
    -- Return the current connection status; unknown if the query fails.
    if not states then
        states = fetch_node_status()
    end

    if not states then
        return { id = node_id, online = false, available = false, response = "Status unbekannt" }
    end

    local online = states[node_id] == true
    return {
        id = node_id,
        online = online,
        available = online,
        response = online and "Verbunden" or "Nicht verbunden"
    }
end

local function print_table(nodes_status)
    -- Gibt Node-Status als Tabelle aus
    print("\n" .. string.rep("=", 90))
    print(string.format("%-8s %-12s %-12s %-10s %-10s %s", "Node", "Status", "Verfügbar", "Kapazität", "Priorität", "Gerät/Beschreibung"))
    print(string.rep("=", 90))

    for _, status in ipairs(nodes_status) do
        local node_id = status.id
        local config = NODES[node_id]

        local status_icon = status.online and "🟢 Online" or "🔴 Offline"
        local avail_icon = status.available and "✅ Ja" or "❌ Nein"
        local capacity = config.capacity or "unknown"
        local priority = config.priority or "-"
        local device = config.device or config.description or ""

        print(string.format("%-8s %-12s %-12s %-10s %-10s %s", node_id, status_icon, avail_icon, capacity, priority, device))
    end

    print(string.rep("=", 90))
    print(string.format("\nGeprüft am: %s", os.date("%Y-%m-%d %H:%M:%S")))
end

local function print_json(nodes_status)
    -- Gibt Node-Status als JSON aus
    local output = {
        timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
        nodes = {}
    }

    for _, status in ipairs(nodes_status) do
        local node_id = status.id
        output.nodes[node_id] = {
            status = status,
            config = NODES[node_id]
        }
    end

    print(json.encode(output))
end

local function main()
    -- Argument parsing
    local args = {}
    for _, arg in ipairs(arg) do
        if arg == "--format" or arg == "-f" then
            args.format = arg
        elseif arg == "--save" or arg == "-s" then
            args.save = arg
        end
    end

    local format = "table"
    local save_file = nil

    for i = 1, #arg do
        if arg[i] == "--format" or arg[i] == "-f" then
            format = arg[i + 1] or "table"
        elseif arg[i] == "--save" or arg[i] == "-s" then
            save_file = arg[i + 1]
        end
    end

    print("🔍 Prüfe Node-Status...")

    -- Prüfe alle Nodes
    local nodes_status = {}
    local sorted_nodes = {}
    for node_id in pairs(NODES) do
        table.insert(sorted_nodes, node_id)
    end
    table.sort(sorted_nodes)

    for _, node_id in ipairs(sorted_nodes) do
        io.stdout:write(string.format("  → %s...", node_id))
        io.stdout:flush()
        local status = check_node_status(node_id)
        table.insert(nodes_status, status)
        io.stdout:write(status.online and "✓\n" or "✗\n")
    end

    -- Ausgabe
    if format == "table" then
        print_table(nodes_status)
    else
        print_json(nodes_status)
    end

    -- Speichern
    if save_file then
        local output = {
            timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
            nodes = {}
        }
        for _, s in ipairs(nodes_status) do
            output.nodes[s.id] = s
        end

        local file, err = io.open(save_file, "w")
        if file then
            file:write(json.encode(output))
            file:close()
            print(string.format("\n💾 Gespeichert: %s", save_file))
        else
            print(string.format("\n⚠️  Konnte Datei nicht schreiben: %s", err))
        end
    end

    -- Zusammenfassung
    local online_count = 0
    for _, s in ipairs(nodes_status) do
        if s.online then
            online_count = online_count + 1
        end
    end
    print(string.format("\n📊 Zusammenfassung: %d/%d Nodes online", online_count, #nodes_status))
end

main()
