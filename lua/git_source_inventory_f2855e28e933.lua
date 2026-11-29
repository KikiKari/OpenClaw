#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "8f6762ea150db674e3c7f723bf46cb58a731da666bf82c2e0e573504bba3223c", "source_sha256": "42646f32f72b1ca4e041673cd4a65a4b6611379252e110d53df9fb001a5ba6de", "target_language": "lua"}
-- git_source_inventory.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/git_source_inventory.py
-- Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

--[[Git tree inventory and batched selected-blob loading.]]

local function write_private(path, data)
    local fd = assert(io.open(path, "wb"))
    fd:write(data)
    fd:close()
    os.execute("chmod 600 " .. path)
end

local function snapshot(manager, run_id, run_attempt, workflow_sha)
    local function repository_index(source)
        local name = tostring(source.repo)
        local mirror = manager.QUELLEN_DIR .. "/" .. name .. ".git"

        local function git(...)
            local args = {...}
            local cmd = "git -C " .. mirror .. " " .. table.concat(args, " ")
            local handle = io.popen(cmd)
            local result = handle:read("*a")
            handle:close()
            return result
        end

        local refs_output = git("for-each-ref", "--format=%(refname:strip=2)%00%(objectname)", "refs/heads")
        local refs = {}
        for line in refs_output:gmatch("[^\r\n]+") do
            local branch_bytes, commit = line:match("(.-)\0(.+)")
            local branch = branch_bytes
            if source.branches == "alle" or vim.tbl_contains(source.branches, branch) then
                table.insert(refs, {branch, commit})
            end
        end

        local function branch_index(item)
            local branch, commit = item[1], item[2]
            local paths = {}
            local ls_tree_output = git("ls-tree", "-r", "-z", "--full-tree", commit)
            for entry in ls_tree_output:gmatch("[^%z]+") do
                if entry ~= "" then
                    local meta, path = entry:match("(.-)\t(.+)")
                    local _, kind = meta:match("(%S+) (%S+)")
                    local suffix = path:match(".*%.([^%.]+)$") or ""
                    if kind == "blob" and manager.QUELLSPRACHEN[suffix:lower()] then
                        table.insert(paths, path)
                    end
                end
            end
            return branch, {commit = commit, paths = paths}
        end

        local branches = {}
        for _, item in ipairs(refs) do
            local branch, data = branch_index(item)
            branches[branch] = data
        end

        if not next(branches) or (source.branches ~= "alle" and vim.fn.len(vim.fn.keys(branches)) ~= vim.fn.len(source.branches)) then
            error("incomplete source branches")
        end
        return name, branches
    end

    local repositories = {}
    for _, source in ipairs(manager.QUELLEN) do
        local name, branches = repository_index(source)
        repositories[name] = branches
    end
    return {version = 1, run_id = run_id, run_attempt = run_attempt,
            workflow_sha = workflow_sha, repositories = repositories}
end

local function prepare_git_sources(manager, directory, state, priority, count, run_id, run_attempt, workflow_sha)
    --[[Index pinned Git trees and materialize only selected source blobs.]]

    local function git(mirror, ...)
        local args = {...}
        local cmd = "git -C " .. mirror .. " " .. table.concat(args, " ")
        local handle = io.popen(cmd)
        local result = handle:read("*a")
        handle:close()
        return result
    end

    os.execute("mkdir -p " .. manager.QUELLEN_DIR)

    local function update(source)
        local repo = tostring(source.repo)
        local mirror = manager.QUELLEN_DIR .. "/" .. repo .. ".git"
        local result
        if vim.fn.isdirectory(mirror) == 1 then
            result = manager._git("remote", "update", "--prune", mirror)
        else
            local url = "https://github.com/" .. manager.GITHUB_BENUTZER .. "/" .. repo .. ".git"
            result = manager._git("clone", "--mirror", "--filter=blob:none", url, mirror)
        end
        if result.returncode ~= 0 then
            error(repo .. ": Quellspiegel nicht verfuegbar")
        end
    end

    for _, source in ipairs(manager.QUELLEN) do
        update(source)
    end

    local index = snapshot(manager, run_id, run_attempt, workflow_sha)
    local sources = {}

    local function list_branch(item)
        local repo, branch, commit = item[1], item[2], item[3]
        local mirror = manager.QUELLEN_DIR .. "/" .. repo .. ".git"
        local records = {}
        local ls_tree_output = git(mirror, "ls-tree", "-r", "-z", "--full-tree", commit)
        for entry in ls_tree_output:gmatch("[^%z]+") do
            if entry ~= "" then
                local metadata, raw_path = entry:match("(.-)\t(.+)")
                local mode, kind, oid = metadata:match("(%S+) (%S+) (%S+)")
                if kind == "blob" and (mode == "100644" or mode == "100755") then
                    local path = raw_path:gsub("\\\\", "/")
                    local language = manager.QUELLSPRACHEN[vim.fn.fnamemodify(path, ":e"):lower()]
                    local skip = false
                    for _, pattern in ipairs(manager.AUSSCHLUSS) do
                        if "/" .. path:find(pattern, 1, true) then
                            skip = true
                            break
                        end
                    end
                    if language and not skip and oid:match("^[0-9a-f]+$") and #oid == 40 then
                        table.insert(records, {repo, branch, commit, path, language, oid})
                    end
                end
            end
        end
        return records
    end

    local branches = {}
    for repo, details in pairs(index.repositories) do
        for branch, data in pairs(details) do
            table.insert(branches, {repo, branch, data.commit})
        end
    end

    for _, records in ipairs(branches) do
        local branch_records = list_branch(records)
        for _, record in ipairs(branch_records) do
            table.insert(sources, record)
        end
    end

    local grouped = {}
    for _, source_data in ipairs(sources) do
        local repo, branch, commit, path, language, oid = table.unpack(source_data)
        local origin = repo .. "@" .. branch .. ":" .. path
        local item = grouped[oid]
        if not item then
            item = {
                blob = oid,
                repo = repo,
                commit = commit,
                path = path,
                sprache = language,
                herkunft = {},
                prioritaet = manager._prioritaet(path, language)
            }
            grouped[oid] = item
        end
        table.insert(item.herkunft, origin)
    end

    local rank = {high = 0, medium = 1, low = 2}
    local candidates = {}
    for _, item in pairs(grouped) do
        if priority == "alle" or item.prioritaet == priority then
            table.insert(candidates, item)
        end
    end

    table.sort(candidates, function(a, b)
        if rank[a.prioritaet] == rank[b.prioritaet] then
            return vim.fn.fnamemodify(a.path, ":t") < vim.fn.fnamemodify(b.path, ":t")
        else
            return rank[a.prioritaet] < rank[b.prioritaet]
        end
    end)

    local cursor = state.auswahl_blob_cursor and state.auswahl_blob_cursor[priority]
    if cursor then
        local pos
        for i, item in ipairs(candidates) do
            if item.blob == cursor then
                pos = i
                break
            end
        end
        if pos then
            local rotated = {}
            for i = pos + 1, #candidates do
                table.insert(rotated, candidates[i])
            end
            for i = 1, pos do
                table.insert(rotated, candidates[i])
            end
            candidates = rotated
        end
    end

    local selected = {}
    for i = 1, math.min(count, #candidates) do
        table.insert(selected, candidates[i])
    end

    local by_repo = {}
    for _, item in ipairs(selected) do
        if not by_repo[item.repo] then
            by_repo[item.repo] = {}
        end
        table.insert(by_repo[item.repo], item)
    end

    local function read_blobs(pair)
        local repo, items = pair[1], pair[2]
        local mirror = manager.QUELLEN_DIR .. "/" .. repo .. ".git"
        local requested = ""
        for _, item in ipairs(items) do
            requested = requested .. item.blob .. "\n"
        end

        local checks_output = git(mirror, "cat-file", "--batch-check=%(objectname) %(objecttype) %(objectsize)", requested)
        local checks = {}
        for line in checks_output:gmatch("[^\r\n]+") do
            table.insert(checks, line)
        end

        if #checks ~= #items then
            error("incomplete Git blob metadata")
        end

        local eligible = {}
        for i, item in ipairs(items) do
            local line = checks[i]
            local fields = {}
            for field in line:gmatch("%S+") do
                table.insert(fields, field)
            end
            if #fields ~= 3 or fields[1] ~= item.blob or fields[2] ~= "blob" then
                error("invalid Git blob metadata")
            end
            local size = tonumber(fields[3])
            if size <= manager.MAX_BYTES then
                table.insert(eligible, {item, size})
            end
        end

        if #eligible == 0 then
            return {}
        end

        local wanted = ""
        for _, pair in ipairs(eligible) do
            local item = pair[1]
            wanted = wanted .. item.blob .. "\n"
        end

        local output = git(mirror, "cat-file", "--batch", wanted)
        local result = {}
        local lines = {}
        for line in output:gmatch("[^\r\n]*[\r\n]*") do
            table.insert(lines, line)
        end

        local idx = 1
        for _, pair in ipairs(eligible) do
            local item, size = pair[1], pair[2]
            local header_line = lines[idx]
            idx = idx + 1
            local header_parts = {}
            for part in header_line:gmatch("%S+") do
                table.insert(header_parts, part)
            end
            if #header_parts ~= 3 or header_parts[1] ~= item.blob or header_parts[2] ~= "blob" or tonumber(header_parts[3]) ~= size then
                error("invalid Git blob response")
            end
            local raw = ""
            for j = 1, size do
                raw = raw .. lines[idx]:sub(j, j)
            end
            idx = idx + 1
            if #raw ~= size or lines[idx - 1]:sub(-1) ~= "\n" then
                error("incomplete Git blob response")
            end
            table.insert(result, {item, raw})
        end
        return result
    end

    local loaded = {}
    for repo, items in pairs(by_repo) do
        local results = read_blobs({repo, items})
        for _, result in ipairs(results) do
            local item, raw = result[1], result[2]
            loaded[item.blob] = raw
        end
    end

    local source_dir = directory .. "/sources"
    os.execute("mkdir -p " .. source_dir)
    os.execute("chmod 700 " .. source_dir)

    local inventory = {}
    local last_blob = nil
    for _, item in ipairs(selected) do
        local raw = loaded[item.blob]
        if raw and raw:match("%S") and not manager.enthaelt_zugangsdaten(raw) then
            local sha256 = require("openssl").digest.new("sha256"):final(raw):gsub("..", function(hex) return string.char(tonumber(hex, 16)) end):gsub(".", function(c) return string.format("%02x", string.byte(c)) end)
            local digest = sha256:sub(1, 32)
            local target = source_dir .. "/" .. digest
            if not vim.fn.filereadable(target) then
                write_private(target, raw)
            end
            local source_path = item.path
            local stem = vim.fn.fnamemodify(source_path, ":r")
            table.insert(inventory, {
                hash = digest:sub(1, 16),
                name = vim.fn.fnamemodify(source_path, ":t"),
                stamm = stem,
                sprache = item.sprache,
                bytes = #raw,
                pfad = target,
                herkunft = item.herkunft,
                prioritaet = item.prioritaet,
                css_only = false,
                source_blob = item.blob,
                source_repo = item.repo,
                source_commit = item.commit,
                source_path = item.path,
                source_sha256 = digest
            })
            last_blob = item.blob
        end
    end

    return index, inventory, last_blob
end

return {
    snapshot = snapshot,
    prepare_git_sources = prepare_git_sources
}
