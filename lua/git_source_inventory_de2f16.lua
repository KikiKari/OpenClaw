#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "654ac58c8ff4581eed8ad3f9e31e6bff9a074a1a7d21bf78701dd62f5a69a8e5", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "lua"}
-- git_source_inventory.py — portiert nach lua
-- Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/git_source_inventory.py
-- Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

-- Git tree inventory and batched selected-blob loading.

local M = {}

local function shell_quote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function split_bytes(value, separator)
    local result = {}
    local start = 1

    while true do
        local at = value:find(separator, start, true)
        if not at then
            result[#result + 1] = value:sub(start)
            break
        end
        result[#result + 1] = value:sub(start, at - 1)
        start = at + #separator
    end

    return result
end

local function join_path(directory, name)
    if directory == "" or directory == "." then
        return directory == "." and ("./" .. name) or name
    end
    return directory:gsub("/+$", "") .. "/" .. name
end

local function basename(path)
    return path:match("([^/]*)$") or path
end

local function suffix(path)
    local name = basename(path)
    local dot = name:match("^.*()%.")
    if dot and dot > 1 then
        return name:sub(dot):lower()
    end
    return ""
end

local function stem(path)
    local name = basename(path)
    local ext = suffix(path)
    if ext ~= "" then
        return name:sub(1, #name - #ext)
    end
    return name
end

local function run_command(arguments, input)
    local stdout_path = os.tmpname()
    local stderr_path = os.tmpname()
    local input_path = os.tmpname()

    local input_file = assert(io.open(input_path, "wb"))
    if input then
        input_file:write(input)
    end
    input_file:close()

    local command_parts = { "timeout", "1800" }
    for _, argument in ipairs(arguments) do
        command_parts[#command_parts + 1] = shell_quote(argument)
    end

    local command = table.concat(command_parts, " ")
        .. " < " .. shell_quote(input_path)
        .. " > " .. shell_quote(stdout_path)
        .. " 2> " .. shell_quote(stderr_path)

    local ok, why, code = os.execute(command)
    local succeeded = ok == true or ok == 0 or (why == "exit" and code == 0)

    local stdout_file = assert(io.open(stdout_path, "rb"))
    local stdout = stdout_file:read("*a")
    stdout_file:close()

    local stderr_file = assert(io.open(stderr_path, "rb"))
    local stderr = stderr_file:read("*a")
    stderr_file:close()

    os.remove(stdout_path)
    os.remove(stderr_path)
    os.remove(input_path)

    if not succeeded then
        error("command failed: " .. table.concat(arguments, " ") .. ": " .. stderr, 2)
    end
    return stdout
end

local function git(mirror, ...)
    local arguments = { "git", "-C", tostring(mirror) }
    for i = 1, select("#", ...) do
        arguments[#arguments + 1] = select(i, ...)
    end
    return run_command(arguments)
end

local function has_language(languages, extension)
    return languages[extension] ~= nil and languages[extension] ~= false
end

local function selected_branch(source, branch)
    if source.branches == "alle" then
        return true
    end
    for _, candidate in ipairs(source.branches) do
        if candidate == branch then
            return true
        end
    end
    return false
end

local function branch_set(branches)
    local result = {}
    for _, branch in ipairs(branches) do
        result[branch] = true
    end
    return result
end

local function mkdir(path, mode)
    local ok, why, code = os.execute("mkdir -p " .. shell_quote(path))
    if not (ok == true or ok == 0 or (why == "exit" and code == 0)) then
        error("could not create directory: " .. path, 2)
    end
    if mode then
        local chmod_ok, chmod_why, chmod_code =
            os.execute("chmod " .. mode .. " " .. shell_quote(path))
        if not (chmod_ok == true or chmod_ok == 0
            or (chmod_why == "exit" and chmod_code == 0)) then
            error("could not set directory permissions: " .. path, 2)
        end
    end
end

local function path_exists(path)
    local file = io.open(path, "rb")
    if file then
        file:close()
        return true
    end
    local ok = os.execute("test -e " .. shell_quote(path) .. " >/dev/null 2>&1")
    return ok == true or ok == 0
end

function M.write_private(path, data)
    local temporary = os.tmpname()
    local file = assert(io.open(temporary, "wb"))
    file:write(data)
    file:close()

    local chmod_ok, chmod_why, chmod_code =
        os.execute("chmod 600 " .. shell_quote(temporary))
    if not (chmod_ok == true or chmod_ok == 0
        or (chmod_why == "exit" and chmod_code == 0)) then
        os.remove(temporary)
        error("could not set private file permissions", 2)
    end

    local link_ok, link_why, link_code =
        os.execute("ln " .. shell_quote(temporary) .. " " .. shell_quote(path))
    os.remove(temporary)
    if not (link_ok == true or link_ok == 0
        or (link_why == "exit" and link_code == 0)) then
        error("could not create private file: " .. path, 2)
    end
end

function M.snapshot(manager, run_id, run_attempt, workflow_sha)
    local function repository_index(source)
        local name = tostring(source.repo)
        local mirror = join_path(manager.QUELLEN_DIR, name .. ".git")

        local refs = split_bytes(
            git(mirror, "for-each-ref", "--format=%(refname:strip=2)%00%(objectname)", "refs/heads"),
            "\n"
        )
        local selected = {}

        for _, line in ipairs(refs) do
            if line ~= "" then
                local nul = line:find("\0", 1, true)
                if nul then
                    local branch = line:sub(1, nul - 1)
                    local commit = line:sub(nul + 1):gsub("\r$", "")
                    if selected_branch(source, branch) then
                        selected[#selected + 1] = { branch, commit }
                    end
                end
            end
        end

        local branches = {}
        for _, item in ipairs(selected) do
            local branch, commit = item[1], item[2]
            local paths = {}
            local entries = split_bytes(
                git(mirror, "ls-tree", "-r", "-z", "--full-tree", commit),
                "\0"
            )

            for _, entry in ipairs(entries) do
                if entry ~= "" then
                    local tab = entry:find("\t", 1, true)
                    if tab then
                        local metadata = entry:sub(1, tab - 1)
                        local path = entry:sub(tab + 1)
                        local fields = split_bytes(metadata, " ")
                        if fields[2] == "blob"
                            and basename(path) ~= "test-skill-contract.py"
                            and has_language(manager.QUELLSPRACHEN, suffix(path)) then
                            paths[#paths + 1] = path
                        end
                    end
                end
            end

            branches[branch] = { commit = commit, paths = paths }
        end

        if #selected == 0 then
            error("incomplete source branches", 2)
        end
        if source.branches ~= "alle" then
            local expected = branch_set(source.branches)
            for branch in pairs(expected) do
                if not branches[branch] then
                    error("incomplete source branches", 2)
                end
            end
            for branch in pairs(branches) do
                if not expected[branch] then
                    error("incomplete source branches", 2)
                end
            end
        end

        return name, branches
    end

    local repositories = {}
    for _, source in ipairs(manager.QUELLEN) do
        local name, branches = repository_index(source)
        repositories[name] = branches
    end

    return {
        version = 1,
        run_id = run_id,
        run_attempt = run_attempt,
        workflow_sha = workflow_sha,
        repositories = repositories
    }
end

local function sha256(data)
    local temporary = os.tmpname()
    local file = assert(io.open(temporary, "wb"))
    file:write(data)
    file:close()

    local output = run_command({ "sha256sum", temporary })
    os.remove(temporary)
    local digest = output:match("^([0-9a-fA-F]+)")
    if not digest then
        error("could not calculate SHA-256 digest", 2)
    end
    return digest:lower()
end

local function is_blank(data)
    return data:match("^[%s]*$") ~= nil
end

function M.prepare_git_sources(manager, directory, state, priority, count,
                               run_id, run_attempt, workflow_sha)
    -- Index pinned Git trees and materialize only selected source blobs.
    mkdir(manager.QUELLEN_DIR)

    local function update(source)
        local repo = tostring(source.repo)
        local mirror = join_path(manager.QUELLEN_DIR, repo .. ".git")
        local result

        if path_exists(mirror) then
            result = manager:_git("remote", "update", "--prune", { verzeichnis = mirror })
        else
            local url = "https://github.com/" .. tostring(manager.GITHUB_BENUTZER)
                .. "/" .. repo .. ".git"
            result = manager:_git("clone", "--mirror", "--filter=blob:none", url, mirror)
        end

        if not result or result.returncode ~= 0 then
            error(repo .. ": Quellspiegel nicht verfuegbar", 2)
        end
    end

    for _, source in ipairs(manager.QUELLEN) do
        update(source)
    end

    local index = M.snapshot(manager, run_id, run_attempt, workflow_sha)
    local sources = {}

    local function list_branch(repo, branch, commit)
        local mirror = join_path(manager.QUELLEN_DIR, repo .. ".git")
        local records = {}
        local entries = split_bytes(
            git(mirror, "ls-tree", "-r", "-z", "--full-tree", commit),
            "\0"
        )

        for _, entry in ipairs(entries) do
            if entry ~= "" then
                local tab = entry:find("\t", 1, true)
                if tab then
                    local metadata = entry:sub(1, tab - 1)
                    local raw_path = entry:sub(tab + 1)
                    local fields = split_bytes(metadata, " ")
                    local mode, kind, oid = fields[1], fields[2], fields[3]

                    if kind == "blob" and (mode == "100644" or mode == "100755") then
                        local path = raw_path:gsub("\\\\", "/")
                        local language = manager.QUELLSPRACHEN[suffix(path)]
                        local excluded = false

                        if language == nil or basename(path) == "test-skill-contract.py" then
                            excluded = true
                        else
                            for _, pattern in ipairs(manager.AUSSCHLUSS) do
                                if ("/" .. path):find(pattern, 1, true) then
                                    excluded = true
                                    break
                                end
                            end
                        end

                        if not excluded then
                            if not oid:match("^[0-9a-f][0-9a-f]+$") or #oid ~= 40 then
                                error("invalid Git blob identity", 2)
                            end
                            records[#records + 1] = {
                                repo = repo,
                                branch = branch,
                                commit = commit,
                                path = path,
                                language = language,
                                oid = oid
                            }
                        end
                    end
                end
            end
        end

        return records
    end

    local branches = {}
    for _, source in ipairs(manager.QUELLEN) do
        local repo = tostring(source.repo)
        local details = index.repositories[repo] or {}
        local branch_names = {}
        for branch in pairs(details) do
            branch_names[#branch_names + 1] = branch
        end
        table.sort(branch_names)
        for _, branch in ipairs(branch_names) do
            branches[#branches + 1] = {
                repo = repo,
                branch = branch,
                commit = details[branch].commit
            }
        end
    end

    for _, branch_info in ipairs(branches) do
        local records = list_branch(branch_info.repo, branch_info.branch, branch_info.commit)
        for _, record in ipairs(records) do
            sources[#sources + 1] = record
        end
    end

    local grouped = {}
    local grouped_order = {}
    for _, source in ipairs(sources) do
        local origin = source.repo .. "@" .. source.branch .. ":" .. source.path
        local item = grouped[source.oid]
        if not item then
            item = {
                blob = source.oid,
                repo = source.repo,
                commit = source.commit,
                path = source.path,
                sprache = source.language,
                herkunft = {},
                prioritaet = manager:_prioritaet(source.path, source.language)
            }
            grouped[source.oid] = item
            grouped_order[#grouped_order + 1] = item
        end
        item.herkunft[#item.herkunft + 1] = origin
    end

    local rank = { high = 0, medium = 1, low = 2 }
    local candidates = {}
    for _, item in ipairs(grouped_order) do
        if priority == "alle" or item.prioritaet == priority then
            candidates[#candidates + 1] = item
        end
    end

    table.sort(candidates, function(a, b)
        local rank_a = rank[a.prioritaet] or math.huge
        local rank_b = rank[b.prioritaet] or math.huge
        if rank_a ~= rank_b then
            return rank_a < rank_b
        end
        local name_a = basename(a.path)
        local name_b = basename(b.path)
        if name_a ~= name_b then
            return name_a < name_b
        end
        return false
    end)

    local cursor
    if state and state.auswahl_blob_cursor then
        cursor = state.auswahl_blob_cursor[priority]
    end
    if cursor then
        local position
        for i, item in ipairs(candidates) do
            if item.blob == cursor then
                position = i
                break
            end
        end
        if position then
            local rotated = {}
            for i = position + 1, #candidates do
                rotated[#rotated + 1] = candidates[i]
            end
            for i = 1, position do
                rotated[#rotated + 1] = candidates[i]
            end
            candidates = rotated
        end
    end

    local selected = {}
    local limit = math.max(0, math.floor(count or 0))
    for i = 1, math.min(limit, #candidates) do
        selected[#selected + 1] = candidates[i]
    end

    local by_repo = {}
    local repo_order = {}
    for _, item in ipairs(selected) do
        if not by_repo[item.repo] then
            by_repo[item.repo] = {}
            repo_order[#repo_order + 1] = item.repo
        end
        by_repo[item.repo][#by_repo[item.repo] + 1] = item
    end

    local function read_blobs(repo, items)
        local mirror = join_path(manager.QUELLEN_DIR, repo .. ".git")
        local requested = {}
        for _, item in ipairs(items) do
            requested[#requested + 1] = item.blob .. "\n"
        end

        local checks = split_bytes(
            git(mirror, "cat-file",
                "--batch-check=%(objectname) %(objecttype) %(objectsize)",
                table.concat(requested)),
            "\n"
        )
        if checks[#checks] == "" then
            checks[#checks] = nil
        end
        if #checks ~= #items then
            error("incomplete Git blob metadata", 2)
        end

        local eligible = {}
        for i, item in ipairs(items) do
            local fields = {}
            for field in checks[i]:gmatch("%S+") do
                fields[#fields + 1] = field
            end
            if #fields ~= 3 or fields[1] ~= item.blob or fields[2] ~= "blob"
                or not tonumber(fields[3]) then
                error("invalid Git blob metadata", 2)
            end
            local size = tonumber(fields[3])
            if size <= manager.MAX_BYTES then
                eligible[#eligible + 1] = { item = item, size = size }
            end
        end

        if #eligible == 0 then
            return {}
        end

        local wanted = {}
        for _, entry in ipairs(eligible) do
            wanted[#wanted + 1] = entry.item.blob .. "\n"
        end
        local output = git(mirror, "cat-file", "--batch", table.concat(wanted))
        local position = 1
        local result = {}

        for _, entry in ipairs(eligible) do
            local newline = output:find("\n", position, true)
            if not newline then
                error("invalid Git blob response", 2)
            end
            local header = output:sub(position, newline - 1)
            position = newline + 1

            local fields = {}
            for field in header:gmatch("%S+") do
                fields[#fields + 1] = field
            end
            if #fields ~= 3 or fields[1] ~= entry.item.blob or fields[2] ~= "blob"
                or tonumber(fields[3]) ~= entry.size then
                error("invalid Git blob response", 2)
            end

            local raw = output:sub(position, position + entry.size - 1)
            if #raw ~= entry.size then
                error("incomplete Git blob response", 2)
            end
            position = position + entry.size
            if output:sub(position, position) ~= "\n" then
                error("incomplete Git blob response", 2)
            end
            position = position + 1
            result[#result + 1] = { item = entry.item, raw = raw }
        end

        return result
    end

    local loaded = {}
    for _, repo in ipairs(repo_order) do
        local result = read_blobs(repo, by_repo[repo])
        for _, entry in ipairs(result) do
            loaded[entry.item.blob] = entry.raw
        end
    end

    local source_dir = join_path(directory, "sources")
    mkdir(source_dir, "700")
    local inventory = {}

    for _, item in ipairs(selected) do
        local raw = loaded[item.blob]
        if raw and not is_blank(raw) and not manager:enthaelt_zugangsdaten(raw) then
            local digest = sha256(raw)
            local target = join_path(source_dir, digest)
            if not path_exists(target) then
                M.write_private(target, raw)
            end

            inventory[#inventory + 1] = {
                hash = digest:sub(1, 16),
                name = basename(item.path),
                stamm = stem(item.path),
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
            }
        end
    end

    local last_blob
    if #selected > 0 then
        last_blob = selected[#selected].blob
    end

    return index, inventory, last_blob
end

return M
