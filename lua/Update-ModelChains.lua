#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "bc9cfbfe902c57efac3006a0e6807a7d79a2ad50031986c3d94e66c5f50279cf", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "lua"}
-- Update-ModelChains.ps1 — portiert nach lua
-- Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
-- Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

-- Run in an administrative PowerShell on the Windows Docker host.
-- Updates both running containers.
-- Note: This Lua script assumes the presence of a minimal shell environment
-- with access to 'docker', 'python3'/'python', and basic file operations.
-- It also assumes the existence of a 'curl' or 'wget' command for downloads.

local revision = 'b75cb5653e29c7af7532473274d024e3f095a616'
local expected = 'ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea'
local directory = os.getenv('LOCALAPPDATA') .. '\\AbstractionManager\\model-chains'

-- Create directory if not exists
local ok, err = io.open(directory, 'r')
if not ok then
    local mkdir_cmd = 'mkdir -p "' .. directory .. '"'
    local status = os.execute(mkdir_cmd)
    if status ~= 0 then
        error('Failed to create directory: ' .. directory)
    end
end

local updater = directory .. '\\update-model-chains.py'

-- Download updater script
local download_cmd = 'curl -s -o "' .. updater .. '" "https://raw.githubusercontent.com/KikiKari/OpenClaw/' .. revision .. '/abstraction-manager/container/update-model-chains.py"'
local status = os.execute(download_cmd)
if status ~= 0 then
    error('Failed to download update-model-chains.py')
end

-- Verify checksum
local sha256sum_cmd = 'sha256sum "' .. updater .. '"'
local f = io.popen(sha256sum_cmd)
local actual_hash = f:read('*line'):gsub('%s+', ''):gsub('^(%S+).*$', '%1'):lower()
f:close()

if actual_hash ~= expected then
    error('Updater checksum mismatch. Expected: ' .. expected .. ', Got: ' .. actual_hash)
end

-- Helper function to run docker commands
local function docker_exec(args)
    local cmd = 'docker ' .. table.concat(args, ' ')
    local f = io.popen(cmd)
    local output = f:read('*all')
    local status = f:close()
    if status ~= 0 then
        error('Docker failed: ' .. args[1] .. ' ' .. (args[2] or ''))
    end
    return output
end

local targets = {'openclaw-node', 'abstractions-manager'}
local containers = {}

for _, name in ipairs(targets) do
    -- Inspect container
    local inspect_output = docker_exec({'inspect', name})
    local info = assert(load('return ' .. inspect_output))()
    if not info or not info[1] or not info[1].State or not info[1].State.Running then
        error(name .. ' is not running. Start the existing container and rerun.')
    end

    -- Find python executable
    local python_cmd = docker_exec({'exec', name, 'sh', '-c', 'command -v python3 || command -v python'})
    local python = python_cmd:match('^%s*(.-)%s*$') -- trim
    if not python or python == '' then
        error('No Python in ' .. name .. '; nothing has been changed.')
    end

    containers[name] = {
        Info = info[1],
        Python = python
    }

    -- Copy updater to container
    docker_exec({'cp', updater, name .. ':/tmp/update-model-chains.py'})

    -- Validate both containers before changing either one.
    docker_exec({'exec', '--user', '0', name, containers[name].Python, '/tmp/update-model-chains.py'})
end

for _, name in ipairs(targets) do
    local info = containers[name].Info
    local python = containers[name].Python

    -- Stage atomic file replacements now; loaded Python modules remain in memory.
    -- Restart is separately guarded below, so a long manager cycle never blocks installation.
    docker_exec({'exec', '--user', '0', name, python, '/tmp/update-model-chains.py', '--apply'})

    local reportPath = directory .. '\\' .. name .. '-models.json'
    docker_exec({'cp', name .. ':/tmp/abstraction-model-update.json', reportPath})

    local f = io.open(reportPath, 'r')
    if not f then
        error('Failed to open report file: ' .. reportPath)
    end
    local report_json = f:read('*all')
    f:close()

    -- Parse JSON manually (simple version for known structure)
    local report = {}
    local function parse_json_array(str)
        local result = {}
        local i = 1
        while i <= #str do
            if str:sub(i, i) == '[' then
                i = i + 1
                local depth = 1
                local obj_start = i
                while i <= #str and depth > 0 do
                    local c = str:sub(i, i)
                    if c == '[' then depth = depth + 1
                    elseif c == ']' then depth = depth - 1
                    elseif c == '{' and depth == 1 then
                        local obj_end = i
                        local d = 1
                        while obj_end <= #str and d > 0 do
                            local ch = str:sub(obj_end, obj_end)
                            if ch == '{' then d = d + 1
                            elseif ch == '}' then d = d - 1
                            end
                            obj_end = obj_end + 1
                        end
                        local obj_str = str:sub(i, obj_end - 1)
                        local obj = {}
                        for k, v in obj_str:gmatch('"(%w+)"%s*:%s*([^,}]+)') do
                            if v == 'true' then v = true
                            elseif v == 'false' then v = false
                            elseif v:match('^%d+$') then v = tonumber(v)
                            else v = v:gsub('^"(.*)"$', '%1')
                            end
                            obj[k] = v
                        end
                        table.insert(result, obj)
                        i = obj_end
                    end
                    i = i + 1
                end
                break
            end
            i = i + 1
        end
        return result
    end

    report = parse_json_array(report_json)

    local build = directory .. '\\' .. name .. '-image'
    local mkdir_build = 'mkdir -p "' .. build .. '"'
    os.execute(mkdir_build)

    local dockerfile = { 'FROM ' .. info.Image }
    local index = 0

    for _, file in ipairs(report) do
        if file.backup then
            local backup_path = directory .. '\\' .. name .. '-backup-' .. index .. '.py'
            local cp_backup_cmd = 'cp "' .. name .. ':' .. file.backup .. '" "' .. backup_path .. '"'
            os.execute(cp_backup_cmd)
        end

        local mounted = false
        if info.Mounts then
            for _, mount in ipairs(info.Mounts) do
                local dest = mount.Destination or ''
                if dest:sub(-1) == '/' then dest = dest:sub(1, -2) end
                if file.path == mount.Destination or file.path:sub(1, #dest) == dest then
                    mounted = true
                    break
                end
            end
        end

        if not mounted then
            local localName = 'model-' .. index .. '.py'
            local cp_model_cmd = 'docker cp "' .. name .. ':' .. file.path .. '" "' .. build .. '\\' .. localName .. '"'
            os.execute(cp_model_cmd)

            local copyPaths = { localName, file.path }
            local copyPaths_json = '{ "' .. localName .. '", "' .. file.path .. '" }'
            table.insert(dockerfile, 'COPY --chown=' .. file.uid .. ':' .. file.gid .. ' --chmod=' .. file.mode .. ' ' .. copyPaths_json)
        end

        index = index + 1
    end

    if #dockerfile > 1 then
        local image = 'local/' .. name .. ':model-chains-' .. expected:sub(1, 12)
        local dockerfile_path = build .. '\\Dockerfile'
        local f = io.open(dockerfile_path, 'w')
        if not f then
            error('Failed to write Dockerfile: ' .. dockerfile_path)
        end
        for _, line in ipairs(dockerfile) do
            f:write(line .. '\n')
        end
        f:close()

        local build_cmd = 'docker build --pull=false --tag "' .. image .. '" "' .. build .. '"'
        os.execute(build_cmd)

        print('Image for future recreation: ' .. image)
        print('Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.')
    end

    -- Recheck before restart: a scheduler may have started work while the image was built.
    local idle_cmd = 'docker exec --user 0 ' .. name .. ' ' .. python .. ' /tmp/update-model-chains.py --idle'
    local idle_status = os.execute(idle_cmd)
    if idle_status == 0 then
        local restart_cmd = 'docker restart --timeout 30 ' .. name
        os.execute(restart_cmd)
    elseif idle_status == 3 * 256 then -- Lua returns exit code * 256
        print(name .. ' has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.')
    else
        error('Could not recheck ' .. name .. ' before restart.')
    end

    docker_exec({'exec', '--user', '0', name, python, '/tmp/update-model-chains.py'})
end

for _, name in ipairs(targets) do
    docker_exec({'exec', '--user', '0', name, containers[name].Python, '/tmp/update-model-chains.py', '--smoke'})
end

print('Reports: ' .. directory)
print('No model weights were removed. The Windows Companion app was not modified.')
