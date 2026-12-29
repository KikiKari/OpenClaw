#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "ed9fe4dc8946a698b406e8323d58f556ea9e839299be4b1f1a98ce75c6229902", "source_sha256": "dee073b71ed62ff77e8afb8d91e3d2effd830203f22544571f4242b1d3f226ff", "target_language": "lua"}
-- gateway_transport.py — portiert nach lua
-- Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
-- Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

local json_ok, json = pcall(require, "cjson.safe")
if not json_ok then
    local ok, module = pcall(require, "cjson")
    if not ok then
        error("gateway_transport requires cjson.safe or cjson")
    end
    json = module
end

local socket_ok, socket = pcall(require, "socket")
if not socket_ok then
    socket = nil
end

local http_ok, http = pcall(require, "socket.http")
if not http_ok then
    http = nil
end

local https_ok, https = pcall(require, "ssl.https")
if not https_ok then
    https = nil
end

local ltn12_ok, ltn12 = pcall(require, "ltn12")
if not ltn12_ok then
    ltn12 = nil
end

local phases = require("model_phases")
local can_retry_failed = phases.can_retry_failed or phases

local M = {}

local FAILURE_REASONS = {
    provider_billing = true,
    provider_authentication = true,
    provider_permission = true,
    provider_rate_limit = true,
    provider_invalid_request = true,
    provider_model_unavailable = true,
    provider_server_error = true,
    provider_timeout = true,
    provider_transport = true,
    provider_invalid_response = true,
    provider_http_error = true,
    provider_response_too_large = true,
    provider_invalid_json = true,
    provider_missing_fields = true,
    provider_incomplete_finish = true,
    provider_empty_content = true,
    provider_usage_limit = true,
    worker_failed = true,
    worker_input_or_system = true,
    worker_invalid_job = true,
    worker_node_mismatch = true,
    worker_credential_missing = true,
    worker_invalid_settings = true,
    worker_response_too_large = true,
    worker_exit_nonzero = true,
    worker_unavailable = true,
    worker_job_already_admitted = true,
    worker_capacity = true,
    node_process_restarted = true,
    worker_invalid_response = true,
    source_correction_unsupported = true,
    source_correction_source_hash_mismatch = true,
    source_correction_corrected_hash_mismatch = true,
    source_correction_rejected = true,
}

local function is_integer(value)
    return type(value) == "number" and value == math.floor(value)
end

local function pytruth(value)
    if value == nil or value == false then
        return false
    end
    if type(value) == "string" then
        return value ~= ""
    end
    if type(value) == "number" then
        return value ~= 0
    end
    if type(value) == "table" then
        return next(value) ~= nil
    end
    return true
end

local function is_array(value)
    if type(value) ~= "table" then
        return false
    end
    local count, maximum = 0, 0
    for key in pairs(value) do
        if not is_integer(key) or key < 1 then
            return false
        end
        count = count + 1
        if key > maximum then
            maximum = key
        end
    end
    return count == maximum
end

local TransportUnresolved = {}
TransportUnresolved.__index = TransportUnresolved

function TransportUnresolved:__tostring()
    return self.message or "Gateway transport unresolved"
end

local function unresolved(message)
    error(setmetatable({ message = message, name = "TransportUnresolved" }, TransportUnresolved), 0)
end

M.TransportUnresolved = TransportUnresolved

local function is_unresolved(value)
    return type(value) == "table" and getmetatable(value) == TransportUnresolved
end

local function copy_table(source)
    local result = {}
    for key, value in pairs(source or {}) do
        result[key] = value
    end
    return result
end

local function same_fields(left, right, fields)
    for _, key in ipairs(fields) do
        if left[key] ~= right[key] then
            return false
        end
    end
    return true
end

function M.failure_reason(status)
    local reason = type(status) == "table" and status.reason or nil
    if type(reason) == "string" and FAILURE_REASONS[reason] then
        return reason
    end
    return "unspecified"
end

local function valid_identifier(value)
    return type(value) == "string"
        and #value >= 1
        and #value <= 128
        and value:match("^[A-Za-z0-9_][A-Za-z0-9_:%.%-]*$") ~= nil
end

local function looks_like_secret(value)
    local lower = value:lower()
    return lower:match("^sk[-_]") ~= nil
        or lower:match("^gh[pousr]_") ~= nil
        or lower:match("^github_pat_") ~= nil
        or lower:match("^tvly%-") ~= nil
        or lower:match("^fc%-") ~= nil
        or lower:match("^xox[baprs]%-") ~= nil
end

function M.safe_diagnostics(status)
    local raw = type(status) == "table" and status.diagnostics or {}
    if not is_array(raw) then
        return {}
    end

    local result = {}
    for index = 1, math.min(#raw, 48) do
        local item = raw[index]
        if type(item) == "table" then
            local model = item.model
            local provider = item.provider
            local reason = item.reason
            if type(model) == "string"
                and #model >= 1
                and #model <= 160
                and model:match("^[A-Za-z0-9_%.:/%-]+$") ~= nil
                and (provider == "openai" or provider == "openrouter"
                    or provider == "ollama" or provider == "docker")
                and type(reason) == "string"
                and FAILURE_REASONS[reason] then
                local detail = {
                    model = model,
                    provider = provider,
                    reason = reason,
                }

                local code = item.http_status
                if is_integer(code) and code >= 100 and code <= 599 then
                    detail.http_status = code
                end

                local error_code = item.error_code
                if is_integer(error_code)
                    and error_code >= -2147483648
                    and error_code <= 2147483647 then
                    detail.error_code = error_code
                elseif valid_identifier(error_code) and not looks_like_secret(error_code) then
                    detail.error_code = error_code
                end

                local error_type = item.error_type
                if valid_identifier(error_type) and not looks_like_secret(error_type) then
                    detail.error_type = error_type
                end

                result[#result + 1] = detail
            end
        end
    end
    return result
end

local function log_warning(format_string, ...)
    local ok, logging = pcall(require, "logging")
    if ok and logging and logging.getLogger then
        local logger = logging.getLogger("abstractions")
        if logger and logger.warning then
            logger:warning(format_string, ...)
            return
        end
    end
    io.stderr:write(string.format(format_string, ...), "\n")
end

function M.log_diagnostics(node, status)
    local allowed = {
        node1 = true,
        node2 = true,
        node3 = true,
        node4 = true,
        node5 = true,
        node6 = true,
    }
    if not allowed[node] then
        return
    end

    for _, item in ipairs(M.safe_diagnostics(status)) do
        local error_code = item.error_code
        local code_kind = is_integer(error_code) and "integer" or "string"
        log_warning(
            "provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s",
            node,
            item.model,
            item.provider,
            item.reason,
            tostring(item.http_status or 0),
            tostring(error_code or "unknown"),
            tostring(item.error_type or "unknown"),
            code_kind
        )
    end
end

function M.gateway_token()
    local token = os.getenv("OPENCLAW_GATEWAY_TOKEN") or ""
    token = token:match("^%s*(.-)%s*$") or ""
    if token ~= "" then
        return token
    end

    local path = os.getenv("OPENCLAW_CONFIG_PATH")
    if not path or path == "" then
        local home = os.getenv("HOME") or ""
        path = home .. "/.openclaw/openclaw.json"
    end

    local file = io.open(path, "rb")
    if not file then
        return ""
    end
    local contents = file:read("*a")
    file:close()

    local config = json.decode(contents)
    if type(config) ~= "table"
        or type(config.gateway) ~= "table"
        or type(config.gateway.auth) ~= "table" then
        return ""
    end

    token = config.gateway.auth.token
    if type(token) == "string" and token:sub(1, 2) ~= "${" then
        return token:match("^%s*(.-)%s*$") or ""
    end
    return ""
end

local function parse_url(url)
    if type(url) ~= "string" then
        return nil
    end
    local scheme, authority = url:match("^([%a][%w+%.%-]*)://([^/]+)")
    if not scheme or not authority then
        return nil
    end

    local hostport = authority:match("@(.+)$") or authority
    local hostname
    if hostport:sub(1, 1) == "[" then
        hostname = hostport:match("^%[([^%]]+)%]")
    else
        hostname = hostport:match("^([^:]+)")
    end
    if not hostname or hostname == "" then
        return nil
    end

    return {
        scheme = scheme:lower(),
        hostname = hostname:lower(),
    }
end

local function default_opener(request, timeout)
    if not ltn12 then
        error("LuaSocket ltn12 is required for Gateway HTTP requests")
    end

    local parsed = parse_url(request.url)
    local client = parsed and parsed.scheme == "https" and https or http
    if not client then
        error("LuaSocket HTTP client is unavailable")
    end

    local chunks = {}
    local response = {}
    local result, code, headers, status = client.request({
        url = request.url,
        method = "POST",
        headers = request.headers,
        source = ltn12.source.string(request.data),
        sink = ltn12.sink.table(chunks),
        timeout = timeout,
    })

    if not result then
        error(code or "HTTP request failed")
    end
    response.body = table.concat(chunks)
    response.status = code
    response.headers = headers
    response.status_line = status
    return response
end

local function read_response(result, limit)
    if type(result) == "string" then
        return result
    end
    if type(result) ~= "table" then
        error("invalid HTTP response")
    end

    if type(result.body) == "string" then
        return result.body
    end
    if type(result.read) == "function" then
        local body = result:read(limit + 1)
        if type(body) ~= "string" then
            error("invalid HTTP response body")
        end
        return body
    end
    error("invalid HTTP response")
end

local GatewayTransport = {}
GatewayTransport.__index = GatewayTransport

local function monotonic_clock()
    if socket and socket.gettime then
        return socket.gettime()
    end
    return os.clock()
end

local function sleep_seconds(duration)
    if socket and socket.sleep then
        return socket.sleep(duration)
    end
    local until_time = os.clock() + duration
    while os.clock() < until_time do
    end
end

function GatewayTransport.new(state, save, url, token, options)
    options = options or {}
    local parsed = parse_url(url)
    if not parsed or (parsed.scheme ~= "http" and parsed.scheme ~= "https") then
        error("invalid Gateway URL")
    end
    if parsed.scheme == "http"
        and parsed.hostname ~= "127.0.0.1"
        and parsed.hostname ~= "localhost"
        and parsed.hostname ~= "::1" then
        error("unencrypted Gateway must use loopback")
    end

    local trimmed_token = type(token) == "string" and (token:match("^%s*(.-)%s*$") or "") or ""
    local timeout = options.timeout or 3900
    local interval = options.interval or 3
    if trimmed_token == "" or timeout <= 0 or interval <= 0 then
        error("Gateway token and positive timeouts required")
    end

    return setmetatable({
        state = state,
        save = save,
        url = url,
        token = trimmed_token,
        timeout = timeout,
        interval = interval,
        opener = options.opener or default_opener,
        clock = options.clock or monotonic_clock,
        sleep = options.sleep or sleep_seconds,
        _cursor = {},
    }, GatewayTransport)
end

function GatewayTransport:_request(node, request, device_id)
    local payload, encode_error = json.encode({
        node = node,
        device_id = device_id,
        request = request,
    })
    if not payload then
        unresolved("Gateway request failed")
    end

    local req = {
        url = self.url,
        data = payload,
        headers = {
            Authorization = "Bearer " .. self.token,
            ["Content-Type"] = "application/json",
        },
    }

    local ok, result = pcall(self.opener, req, node == "node4" and 150 or 40)
    if not ok then
        unresolved("Gateway request failed")
    end

    local read_ok, raw = pcall(read_response, result, 4000000)
    if not read_ok or #raw > 4000000 then
        unresolved("Gateway request failed")
    end

    local data = json.decode(raw)
    if type(data) ~= "table" or data.result == nil then
        unresolved("Gateway request failed")
    end
    if device_id ~= nil and data.device_id ~= device_id then
        unresolved("Gateway request failed")
    end
    return data.result
end

function GatewayTransport:available()
    local result = self:_request("node1", { operation = "availability" })
    if type(result) ~= "table" then
        unresolved("invalid node availability")
    end
    return result
end

function GatewayTransport:_release(original, entry)
    if entry.released then
        return
    end

    local ok, result = pcall(function()
        return self:_request(original.selected_node, {
            operation = "release",
            job_id = original.job_id,
            attempt_id = original.attempt_id,
        }, original.selected_device_id)
    end)
    if not ok then
        if is_unresolved(result) then
            return
        end
        return
    end

    if type(result) == "table"
        and result.status == "released"
        and same_fields(result, original, {
            "job_id",
            "attempt_id",
            "selected_node",
            "target_language",
        }) then
        entry.released = true
        self.save(self.state)
    end
end

local function sha256_hex(value)
    local ok, digest_module = pcall(require, "openssl.digest")
    if not ok or not digest_module then
        error("lua-openssl is required for SHA-256 reconciliation")
    end

    local digest = digest_module.new("sha256")
    digest:update(value)
    local result = digest:final()
    return (result:gsub(".", function(character)
        return string.format("%02x", character:byte())
    end))
end

function GatewayTransport:reconcile_node(node, device, budget)
    budget = budget or 8
    local candidates = {}
    local entries = self.state.auftraege or {}

    for key, entry in pairs(entries) do
        if type(entry) == "table" and not entry.released then
            local job = entry.job or {}
            if job.selected_node == node
                and job.selected_device_id == device
                and (entry.status == "submitted"
                    or entry.status == "unknown"
                    or entry.status == "completed"
                    or entry.status == "failed"
                    or entry.status == "rejected") then
                candidates[#candidates + 1] = { key = key, entry = entry, job = job }
            end
        end
    end

    -- Bevorzugt aktuelle Arbeit; ältere Versuche werden rotiert, ohne die Verteilung zu blockieren.
    local reversed = {}
    for index = #candidates, 1, -1 do
        reversed[#reversed + 1] = candidates[index]
    end
    candidates = reversed

    local old = {}
    for index = 5, #candidates do
        old[#old + 1] = candidates[index]
    end

    local cursor = self._cursor
    local start = 0
    if #old > 0 then
        start = (cursor[node] or 0) % #old
    end
    cursor[node] = start + math.max(1, budget - 4)

    local selected = {}
    for index = 1, math.min(4, #candidates) do
        selected[#selected + 1] = candidates[index]
    end
    if #old > 0 then
        for offset = 0, #old - 1 do
            selected[#selected + 1] = old[((start + offset) % #old) + 1]
        end
    end

    local busy = 0
    local examined = 0
    local required = {
        "source_sha256",
        "target_language",
        "attempt_id",
        "job_id",
        "selected_node",
    }

    for _, candidate in ipairs(selected) do
        if examined >= budget then
            break
        end
        examined = examined + 1

        local key, entry, job = candidate.key, candidate.entry, candidate.job
        local valid = true
        for _, field in ipairs(required) do
            if not pytruth(job[field]) then
                valid = false
                break
            end
        end
        if not valid or key ~= job.source_sha256 .. ":" .. job.target_language then
            goto_continue = true
        else
            local source = pytruth(job.original_source_text) and job.original_source_text or job.source_text
            if type(source) ~= "string" then
                goto_continue = true
            else
                local hash_ok, hash = pcall(sha256_hex, source)
                if not hash_ok or hash ~= job.source_sha256 then
                    goto_continue = true
                else
                    local ok, status = pcall(function()
                        return self:_request(node, {
                            operation = "status",
                            job_id = job.job_id,
                            attempt_id = job.attempt_id,
                        }, device)
                    end)
                    if not ok then
                        if is_unresolved(status) then
                            return 4
                        end
                    elseif type(status) == "table"
                        and same_fields(status, job, {
                            "target_language",
                            "attempt_id",
                            "job_id",
                            "selected_node",
                        }) then
                        local state = status.status
                        if state == "running" then
                            busy = busy + 1
                        elseif state == "released" then
                            if entry.status == "completed"
                                or entry.status == "failed"
                                or entry.status == "unknown"
                                or entry.status == "rejected" then
                                entry.released = true
                                self.save(self.state)
                            end
                        elseif state == "unknown" and status.reason ~= "node_process_restarted" then
                            busy = busy + 1
                        elseif state == "completed" or state == "failed" or state == "unknown" then
                            if entry.status == "submitted" or entry.status == "unknown" then
                                local consume_ok, consume_error = pcall(function()
                                    self:_consume_terminal(job, entry, status)
                                end)
                                if not consume_ok and is_unresolved(consume_error) then
                                    if entry.status ~= state then
                                        goto_continue = true
                                    end
                                end
                                if state == "unknown" then
                                    entry.reconciliation = {
                                        worker_status = "unknown",
                                        reason = "node_process_restarted",
                                        observed_at = os.time(),
                                    }
                                    self.save(self.state)
                                end
                            end
                            if entry.status == state
                                or (state == "completed" and entry.status == "rejected") then
                                self:_release(job, entry)
                            end
                        end
                    end
                end
            end
        end
    end

    return busy
end

function GatewayTransport:release_pending()
    for _, entry in pairs(self.state.auftraege or {}) do
        if type(entry) == "table"
            and (entry.status == "completed"
                or entry.status == "rejected"
                or entry.status == "failed")
            and type(entry.job) == "table" then
            self:_release(entry.job, entry)
        end
    end
end

function GatewayTransport:reject(job, reason)
    -- Vor einem erneuten Versuch wird eine abgeschlossene, aber ungültige Antwort erfasst.
    local key = job.source_sha256 .. ":" .. job.target_language
    local entry = (self.state.auftraege or {})[key]
    if type(entry) ~= "table" or entry.status ~= "completed" then
        return
    end
    if (entry.job or {}).attempt_id ~= job.attempt_id then
        unresolved("rejected attempt identity mismatch")
    end
    entry.status = "rejected"
    entry.validation_error = tostring(reason):sub(1, 500)
    self.save(self.state)
end

local function new_uuid()
    local ok, uuid_module = pcall(require, "uuid")
    if ok and uuid_module then
        if type(uuid_module.new) == "function" then
            return tostring(uuid_module.new())
        elseif type(uuid_module) == "function" then
            return tostring(uuid_module())
        end
    end

    local random = math.random
    local template = "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx"
    return (template:gsub("[xy]", function(character)
        local value = random(0, 15)
        if character == "y" then
            value = (value % 4) + 8
        end
        return string.format("%x", value)
    end))
end

function GatewayTransport:call(job)
    if not pytruth(job.source_sha256)
        or not pytruth(job.target_language)
        or not pytruth(job.selected_device_id) then
        error("missing source identity")
    end

    local key = job.source_sha256 .. ":" .. job.target_language
    self.state.auftraege = self.state.auftraege or {}
    local entries = self.state.auftraege
    local entry = entries[key]

    -- Ein endgültiger Worker-Fehler kann nach Freigabe zu einer anderen expliziten Modellphase führen.
    -- Unbekannte oder noch laufende Versuche werden niemals weitergeschaltet.
    local next_phase = can_retry_failed(entry, job.model_phase)
    local authorized_missing = type(entry) == "table"
        and entry.status == "retry_authorized_missing"
    local fresh

    if type(entry) == "table"
        and (entry.status == "rejected" or next_phase or authorized_missing) then
        if not authorized_missing then
            self:_release(entry.job, entry)
            if not entry.released then
                unresolved("previous attempt release is unresolved")
            end
        end

        local previous = entry
        local original = copy_table(job)
        original.attempt_id = new_uuid()

        local previous_attempts = {}
        for index, attempt in ipairs(previous.previous_attempts or {}) do
            previous_attempts[index] = attempt
        end
        local previous_job = previous.job or {}
        previous_attempts[#previous_attempts + 1] = {
            job_id = previous_job.job_id,
            attempt_id = previous_job.attempt_id,
            selected_node = previous_job.selected_node,
            status = previous.status,
            model_phase = previous_job.model_phase,
            validation_error = previous.validation_error,
            reconciliation = previous.reconciliation,
        }

        entry = {
            job = original,
            status = "submitted",
            previous_attempts = previous_attempts,
        }
        entries[key] = entry
        self.save(self.state)
        fresh = true
    else
        fresh = entry == nil
    end

    if entry == nil then
        local original = copy_table(job)
        original.attempt_id = new_uuid()
        entry = {
            job = original,
            status = "submitted",
        }
        entries[key] = entry
        -- Wenn dieser Schreibvorgang fehlschlägt, darf keine entfernte Übermittlung erfolgen.
        self.save(self.state)
    end

    local original = entry.job
    -- Der Dispatcher prüft nach der Rückkehr des Transports das Job-Objekt.
    for field, value in pairs(original) do
        job[field] = value
    end

    if entry.released and entry.status == "unknown" then
        unresolved("attempt requires reconciliation")
    end
    if entry.response ~= nil then
        self:_release(original, entry)
        return entry.response
    end
    if entry.status == "failed" then
        unresolved("attempt requires reconciliation")
    end

    local status = nil
    if fresh then
        local ok, result = pcall(function()
            return self:_request(original.selected_node, {
                operation = "execute",
                job = original,
            }, original.selected_device_id)
        end)
        if ok then
            status = result
        end
        -- Die Anfrage könnte angenommen worden sein. Abfragen, niemals erneut senden.
    end

    local deadline = self.clock() + self.timeout
    while true do
        if status == nil then
            status = self:_request(original.selected_node, {
                operation = "status",
                job_id = original.job_id,
                attempt_id = original.attempt_id,
            }, original.selected_device_id)
        end

        if type(status) ~= "table" then
            unresolved("attempt is not known by the node")
        end
        if not same_fields(status, original, {
            "job_id",
            "attempt_id",
            "selected_node",
            "target_language",
        }) then
            unresolved("status identity mismatch")
        end

        local state = status.status
        if state == "completed" or state == "failed" or state == "unknown" then
            return self:_consume_terminal(original, entry, status)
        end
        if state ~= "running" or self.clock() >= deadline then
            unresolved("attempt is unresolved")
        end

        self.sleep(self.interval)
        status = nil
    end
end

GatewayTransport.__call = function(self, job)
    return self:call(job)
end

function GatewayTransport:_consume_terminal(original, entry, status)
    local state = status.status

    if state == "completed" then
        local response = status.response
        if type(response) ~= "table"
            or response.status ~= "ok"
            or not same_fields(response, original, {
                "job_id",
                "selected_node",
                "target_language",
            })
            or type(response.code) ~= "string"
            or response.code:match("^%s*$") then
            unresolved("invalid translation result")
        end

        entry.response = response
        entry.status = "completed"
        self.save(self.state)
        M.log_diagnostics(original.selected_node, response)
        self:_release(original, entry)
        return response
    end

    if state == "failed" or state == "unknown" then
        entry.status = state
        entry.failure_reason = M.failure_reason(status)
        entry.diagnostics = M.safe_diagnostics(status)
        if state == "failed" then
            entry.failed_at = os.time()
        end
        self.save(self.state)
        M.log_diagnostics(original.selected_node, status)
        if state == "failed" then
            self:_release(original, entry)
        end
        unresolved("worker_" .. state .. ":" .. entry.failure_reason)
    end

    unresolved("attempt is unresolved")
end

M.GatewayTransport = GatewayTransport

return M
