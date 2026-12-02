#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "a966d5ad616397fb9247ad7c4e8453121a9efaf6d24b831c95cdea6ce8a0665a", "source_sha256": "ec46d2422a1951b63649349b697bfc9daa2ecb303d4ee7467faac94de87c4ab8", "target_language": "lua"}
-- cluster-health.pl — portiert nach lua
-- Quelle: perl5, OpenClaw@main:examples/cluster-health.pl
-- Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

-- OpenClaw Cluster Health Summary (Lua version)

local status_data = {
    node1 = 200,
    node2 = 200,
    node3 = 503,
    node4 = 200
}

local function report()
    for node, code in pairs(status_data) do
        print(string.format("node %s -> HTTP %d", node, code))
    end
end

local function availability()
    local total = 0
    local ok_count = 0
    
    for _, code in pairs(status_data) do
        total = total + 1
        if code == 200 then
            ok_count = ok_count + 1
        end
    end
    
    return math.floor((ok_count / total) * 100)
end

local function main()
    report()
    local p = availability()
    print(string.format("cluster availability: %d %%", p))
end

main()
