#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "ef10a924dae65d8f98da47cc3744be52528cc0b2cab6a15219f2d4c77b4380ba", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "lua"}
-- tiktok-check-profile.js — portiert nach lua
-- Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
-- Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

local json_ok, json = pcall(require, "cjson")
if not json_ok then
    json_ok, json = pcall(require, "dkjson")
end
if not json_ok then
    io.stderr:write("A JSON library (cjson or dkjson) is required\n")
    os.exit(1)
end

local function json_encode(value)
    return json.encode(value)
end

local function json_decode(value)
    return json.decode(value)
end

local function iso_timestamp()
    return os.date("!%Y-%m-%dT%H:%M:%S") .. ".000Z"
end

local raw_username = arg[1]
if not raw_username or raw_username == "" then
    io.stderr:write("Usage: lua tiktok-check-profile.lua <username>\n")
    os.exit(1)
end

local username = raw_username:gsub("^@+", "")
if username == "" then
    io.stderr:write("Username must not be empty\n")
    os.exit(1)
end

local function cpu_count()
    local file = io.open("/proc/cpuinfo", "r")
    if file then
        local count = 0
        for line in file:lines() do
            if line:match("^processor%s*:") then
                count = count + 1
            end
        end
        file:close()
        if count > 0 then
            return count
        end
    end

    local pipe = io.popen("getconf _NPROCESSORS_ONLN 2>/dev/null")
    if pipe then
        local count = tonumber(pipe:read("*a"))
        pipe:close()
        if count and count > 0 then
            return count
        end
    end
    return 1
end

local function reject_busy_node()
    local limit = tonumber(os.getenv("TIKTOK_MAX_LOAD_PER_CPU") or "")
    if not limit or limit <= 0 or limit ~= limit or limit == math.huge then
        return
    end

    local load = 0
    local file = io.open("/proc/loadavg", "r")
    if file then
        load = tonumber(file:read("*l"):match("^(%S+)")) or 0
        file:close()
    end

    local normalized_load = load / math.max(1, cpu_count())
    if normalized_load > limit then
        io.stderr:write(string.format(
            "NODE_BUSY normalizedLoad=%.2f limit=%s\n",
            normalized_load,
            tostring(limit)
        ))
        os.exit(75)
    end
end

reject_busy_node()

local function shell_quote(value)
    return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function sleep(seconds)
    os.execute("sleep " .. tostring(seconds) .. " >/dev/null 2>&1")
end

local function read_file(path, mode)
    local file = io.open(path, mode or "r")
    if not file then
        return nil
    end
    local data = file:read("*a")
    file:close()
    return data
end

local function write_file(path, data, mode)
    local file = assert(io.open(path, mode or "w"))
    file:write(data)
    file:close()
end

local function decode_base64(data)
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local lookup = {}
    for i = 1, #alphabet do
        lookup[alphabet:sub(i, i)] = i - 1
    end

    local output = {}
    local accumulator = 0
    local bits = 0

    for i = 1, #data do
        local char = data:sub(i, i)
        if char == "=" then
            break
        end
        local value = lookup[char]
        if value then
            accumulator = accumulator * 64 + value
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                local byte = math.floor(accumulator / (2 ^ bits)) % 256
                output[#output + 1] = string.char(byte)
                accumulator = accumulator % (2 ^ bits)
            end
        end
    end

    return table.concat(output)
end

local function make_request(method, path, body)
    local body_path
    local command = {
        "curl -sS --max-time 40 -X " .. shell_quote(method),
        "-H " .. shell_quote("Content-Type: application/json")
    }

    if body ~= nil then
        body_path = os.tmpname()
        write_file(body_path, json_encode(body))
        command[#command + 1] = "--data-binary @" .. shell_quote(body_path)
    end

    command[#command + 1] = shell_quote("http://127.0.0.1:" .. tostring(driver_port) .. path)

    local pipe = io.popen(table.concat(command, " ") .. " 2>&1")
    local response = pipe and pipe:read("*a") or ""
    if pipe then
        pipe:close()
    end
    if body_path then
        os.remove(body_path)
    end

    local ok, decoded = pcall(json_decode, response)
    if not ok or type(decoded) ~= "table" then
        error("WebDriver returned an invalid response: " .. response)
    end

    local value = decoded.value
    if type(value) == "table" and value.error then
        error(value.message or value.error)
    end
    return decoded
end

local driver_port = 10000 + (os.time() % 40000)
local driver_log = os.tmpname()
local driver_pid

local function start_driver()
    local command = "chromedriver --port=" .. tostring(driver_port)
        .. " >" .. shell_quote(driver_log) .. " 2>&1 & echo $!"
    local pipe = io.popen(command)
    if pipe then
        driver_pid = tonumber(pipe:read("*l"))
        pipe:close()
    end

    for _ = 1, 50 do
        local request = io.popen(
            "curl -sS --max-time 1 "
                .. shell_quote("http://127.0.0.1:" .. tostring(driver_port) .. "/status")
                .. " 2>/dev/null"
        )
        local response = request and request:read("*a") or ""
        if request then
            request:close()
        end
        local ok, decoded = pcall(json_decode, response)
        if ok and type(decoded) == "table" then
            return
        end
        sleep(0.2)
    end

    error("Unable to start chromedriver: " .. (read_file(driver_log) or ""))
end

local session_id

local function webdriver(method, path, body)
    return make_request(method, "/session/" .. session_id .. path, body)
end

local function execute_script(script)
    local response = webdriver("POST", "/execute/sync", {
        script = script,
        args = {}
    })
    return response.value
end

local function close_browser()
    if session_id then
        pcall(webdriver, "DELETE", "", nil)
        session_id = nil
    end
    if driver_pid then
        os.execute("kill " .. tostring(driver_pid) .. " >/dev/null 2>&1")
        driver_pid = nil
    end
    if driver_log then
        os.remove(driver_log)
    end
end

local function is_visible_script(selector)
    return [[
        const el = document.querySelector(arguments[0]);
        if (!el) return false;
        const style = window.getComputedStyle(el);
        const rect = el.getBoundingClientRect();
        return style.display !== 'none' &&
               style.visibility !== 'hidden' &&
               Number(style.opacity) !== 0 &&
               rect.width > 0 && rect.height > 0;
    ]]
end

local function check_live_status()
    start_driver()

    local chrome_options = {
        args = {
            "--headless=new",
            "--no-sandbox",
            "--disable-dev-shm-usage",
            "--window-size=1920,1080",
            "--user-agent=Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
        }
    }

    local snap_chromium = io.open("/snap/bin/chromium", "r")
    if snap_chromium then
        snap_chromium:close()
        chrome_options.binary = "/snap/bin/chromium"
    end

    local session_response = make_request("POST", "/session", {
        capabilities = {
            alwaysMatch = {
                browserName = "chrome",
                pageLoadStrategy = "eager",
                ["goog:chromeOptions"] = chrome_options
            }
        }
    })

    local session_data = session_response.value or session_response
    session_id = session_data.sessionId
    if not session_id then
        error("WebDriver did not return a session ID")
    end

    webdriver("POST", "/timeouts", {
        pageLoad = 30000,
        script = 30000,
        implicit = 0
    })

    local encoded_username = json_encode(username)
    webdriver("POST", "/url", {
        url = "https://www.tiktok.com/@" .. username
    })

    sleep(2)

    local first_cookie_click = [[
        const candidates = Array.from(document.querySelectorAll('button, [data-e2e="cookie-banner-accept"]'));
        const el = candidates.find(node => {
            const text = (node.innerText || node.textContent || '').trim().toLowerCase();
            return node.getAttribute('data-e2e') === 'cookie-banner-accept' ||
                   text.includes('verstanden') ||
                   text.includes('accept');
        });
        if (el) {
            try { el.click(); return true; } catch (_) {}
        }
        return false;
    ]]
    if execute_script(first_cookie_click) then
        sleep(1)
    end

    local second_cookie_click = [[
        const selectors = [
            { selector: 'button', text: 'akzeptieren' },
            { selector: 'button', text: 'alle akzeptieren' },
            { selector: 'button', text: 'allow all' },
            { selector: 'button', text: 'accept all' },
            { selector: 'button.TUXButton', text: 'accept' },
            { selector: '[data-testid="cookie-policy-banner-accept"]', text: null }
        ];

        for (const item of selectors) {
            const elements = Array.from(document.querySelectorAll(item.selector));
            const el = elements.find(node => {
                if (item.text === null) return true;
                return (node.innerText || node.textContent || '')
                    .trim().toLowerCase().includes(item.text);
            });
            if (el) {
                try { el.click(); } catch (_) {}
                return true;
            }
        }
        return false;
    ]]
    if execute_script(second_cookie_click) then
        sleep(0.5)
    end

    -- Warte auf vollständigen Seitenaufbau und API-Aufrufe.
    sleep(3)
    pcall(function()
        execute_script([[
            return new Promise(resolve => {
                const start = Date.now();
                const check = () => {
                    if (Date.now() - start >= 1000 || document.readyState === 'complete') {
                        resolve(true);
                    } else {
                        setTimeout(check, 100);
                    }
                };
                check();
            });
        ]])
    end)
    sleep(2)

    if os.getenv("DEBUG") == "1" then
        local screenshot_response = webdriver("GET", "/screenshot", nil)
        local screenshot_data = screenshot_response.value
        if screenshot_data then
            write_file("/tmp/tiktok-" .. username .. ".png", decode_base64(screenshot_data), "wb")
        end
    end

    local scope_script = [[
        const scope = document.querySelector(
            '[data-e2e="creator-page-header"], [data-e2e="profile-avatar"]'
        );
        if (!scope) return { liveIcon: false, liveBadge: false, liveIndicator: false };

        const visible = el => {
            if (!el) return false;
            const style = window.getComputedStyle(el);
            const rect = el.getBoundingClientRect();
            return style.display !== 'none' &&
                   style.visibility !== 'hidden' &&
                   Number(style.opacity) !== 0 &&
                   rect.width > 0 && rect.height > 0;
        };

        const icon = scope.querySelector('[data-e2e="live-icon"]');
        const badge = Array.from(scope.querySelectorAll('*')).find(el =>
            /^LIVE$/i.test((el.innerText || el.textContent || '').trim())
        );
        const indicator = scope.querySelector(
            '[class*="live-indicator"], div[class*="LiveBadge"]'
        );

        return {
            liveIcon: visible(icon),
            liveBadge: visible(badge),
            liveIndicator: visible(indicator)
        };
    ]]
    local scoped_indicators = execute_script(scope_script) or {}

    local styles_script = [[
        const selectors = [
            'img[data-e2e="avatar"]',
            'div[data-e2e="profile-avatar"] img',
            '[data-e2e="creator-page-header"] img[alt*="profile"]'
        ];
        const result = [];
        for (const selector of selectors) {
            const el = document.querySelector(selector);
            if (!el) {
                result.push(null);
                continue;
            }

            const computed = window.getComputedStyle(el);
            const parent = el.parentElement;
            const parentComputed = parent ? window.getComputedStyle(parent) : null;
            result.push({
                borderColor: computed.borderColor,
                borderStyle: computed.borderStyle,
                borderWidth: computed.borderWidth,
                outlineColor: computed.outlineColor,
                boxShadow: computed.boxShadow,
                parentBorderColor: parentComputed ? parentComputed.borderColor : null,
                parentBorderStyle: parentComputed ? parentComputed.borderStyle : null,
                parentBorderWidth: parentComputed ? parentComputed.borderWidth : null
            });
        }
        return result;
    ]]
    local styles = execute_script(styles_script) or {}

    local has_live_border = false
    for _, style in ipairs(styles) do
        if type(style) == "table" then
            local red_indicators = {
                style.borderColor,
                style.outlineColor,
                style.parentBorderColor
            }
            for _, color in ipairs(red_indicators) do
                if color and (
                    color:find("255", 1, true)
                    or color:find("red", 1, true)
                    or color:find("rgb(254", 1, true)
                    or color:find("fe2c55", 1, true)
                    or color:find("#fe2c", 1, true)
                ) then
                    has_live_border = true
                    break
                end
            end

            if not has_live_border and style.boxShadow and (
                style.boxShadow:find("255", 1, true)
                or style.boxShadow:find("254", 1, true)
            ) then
                has_live_border = true
            end

            if has_live_border then
                break
            end
        end
    end

    local live_link_script = [[
        const username = ]] .. encoded_username .. [[;
        return Array.from(document.querySelectorAll('a[href]')).some(anchor =>
            (anchor.getAttribute('href') || '').includes('/@' + username + '/live')
        );
    ]]
    local has_live_link = execute_script(live_link_script) == true

    local indicators = {
        liveIcon = scoped_indicators.liveIcon == true,
        liveBadge = scoped_indicators.liveBadge == true,
        liveBorder = has_live_border,
        liveLink = has_live_link,
        liveIndicator = scoped_indicators.liveIndicator == true
    }

    local is_live = indicators.liveIcon
        or indicators.liveBadge
        or indicators.liveBorder
        or indicators.liveLink
        or indicators.liveIndicator

    io.write(json_encode({
        username = username,
        isLive = is_live,
        timestamp = iso_timestamp(),
        indicators = indicators
    }) .. "\n")

    close_browser()
    return is_live
end

local ok, result = xpcall(check_live_status, debug.traceback)
if not ok then
    local message = tostring(result)
    close_browser()
    io.stderr:write(json_encode({
        error = true,
        message = message:match("^[^\n]*") or message,
        stack = message,
        timestamp = iso_timestamp()
    }) .. "\n")
    os.exit(1)
end

os.exit(result and 0 or 1)
