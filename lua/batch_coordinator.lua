#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "caadd65f9970c746288a49ac9559f89cfab4480319475e6fd1477f8a020d9646", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "lua"}
-- batch_coordinator.py — portiert nach lua
-- Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
-- Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

-- Resume a validated Actions batch without changing node identity on retry.
local batch_executor = require("batch_executor")
local batch_preparer = require("batch_preparer")
local batch_state = require("batch_state")
local dependabot_monitor = require("dependabot_monitor")
local observation_queue = require("observation_queue")
local github_actions_inbox = require("github_actions_inbox")

local _last_rebalance = {}

local function monotonic()
  return tonumber(os.clock())
end

local function rebalance_pending(run_id, attempt, records, transport, blocked)
  -- Balance only unclaimed work across freshly verified devices and reserves.
  local now = monotonic()
  local key = run_id .. "/" .. attempt
  if now - (_last_rebalance[key] or -math.huge) < 60 then return end
  _last_rebalance[key] = now

  local pending = {}
  for _, record in pairs(records) do
    if record.status == "pending" then
      table.insert(pending, record)
    end
  end
  if #pending == 0 then return end

  local success, availability = pcall(transport.available)
  if not success or type(availability) ~= "table" then
    dependabot_monitor.health('gateway_batch', run_id .. '/' .. attempt, 'node_pending_rebalance_unavailable')
    return
  end

  local node_ids = availability.node_ids or {}
  local success, manager = pcall(batch_preparer.load_manager)
  if not success then
    dependabot_monitor.health('gateway_batch', run_id .. '/' .. attempt, 'node_pending_rebalance_unavailable')
    return
  end
  local free = manager:node_speicherstatus()

  local supported = {}
  local choices = { "node1", "node2", "node3", "node4", "node5", "node6" }
  for _, n in ipairs(choices) do
    if not blocked[n] and availability[n] == true and type(node_ids[n]) == "string" and node_ids[n] ~= "" and manager:node_hat_reserve(n, node_ids[n], free) then
      table.insert(supported, n)
    end
  end
  if #supported == 0 then
    dependabot_monitor.health('gateway_batch', run_id .. '/' .. attempt, 'node_pending_no_eligible_target')
    return
  end

  local counts = {}
  for _, node in ipairs(supported) do
    counts[node] = 0
  end
  for _, record in pairs(records) do
    local job = record.job or {}
    local selected = job.selected_node
    if selected and counts[selected] then
      counts[selected] = counts[selected] + 1
    end
  end

  local source_counts = {}
  for _, record in pairs(records) do
    local job = record.job or {}
    local sha = job.source_sha256
    if sha then
      source_counts[sha] = (source_counts[sha] or 0) + 1
    end
  end

  for _, record in ipairs(pending) do
    local job = record.job
    local old = job.selected_node
    local text = job.source_text
    if type(text) ~= "string" then goto continue end

    local sha = job.source_sha256
    local weight = #text * (source_counts[sha] or 1)

    local eligible = {}
    for _, node in ipairs(choices) do
      if node_ids[node] and (job.source_contract_version ~= 2 or vim.tbl_contains({ "node2", "node3", "node4", "node6" }, node)) then
        if not blocked[node] and availability[node] == true and type(node_ids[node]) == "string" and node_ids[node] ~= "" and manager:node_hat_reserve(node, node_ids[node], free) then
          table.insert(eligible, node)
        end
      end
    end
    if #eligible == 0 then
      ::continue::
      goto continue
    end

    local target = eligible[1]
    for i = 2, #eligible do
      if counts[eligible[i]] < counts[target] then
        target = eligible[i]
      end
    end

    local current_valid = old and vim.tbl_contains(eligible, old) and job.selected_device_id == node_ids[old]
    if current_valid and (target == old or counts[old] <= counts[target] + 1) then
      ::continue::
      goto continue
    end

    local moved = batch_state.reassign_pending(run_id, attempt, job.job_id, target, node_ids[target])
    if moved then
      if old and counts[old] then
        counts[old] = counts[old] - 1
      end
      counts[target] = counts[target] + 1
      record.job = moved
    end
    ::continue::
  end
end

local function process(manifest, token, transport)
  -- Prepare each new job once and reconcile all attempts using durable state.
  --
  -- The caller supplies a previously authenticated request and must deliver
  -- persisted results to its runner. This function does not publish results.
  github_actions_inbox.validate_jobs(manifest.jobs, manifest.count)
  batch_state.register_batch(manifest)

  local run_id, attempt = manifest.run_id, manifest.run_attempt
  local existing, new_items = {}, {}
  for _, item in ipairs(manifest.jobs) do
    local record = batch_state.get_job(run_id, attempt, item.job_id)
    if not record then
      table.insert(new_items, item)
    else
      local original = record.job
      local excluded_reason = original.excluded_reason
      if excluded_reason == "source_contains_credentials" or excluded_reason == "source_too_large" or
         excluded_reason == "source_invalid_utf8" or excluded_reason == "source_target_ineligible" or
         excluded_reason == "source_empty" then
        dependabot_monitor.health("gateway_worker", run_id .. "/" .. attempt .. "/" .. item.job_id, excluded_reason)
      end
      for _, key in ipairs({ "source_sha256", "source_language", "target_language" }) do
        if original[key] ~= item[key] then
          error("persisted job does not match request")
        end
      end
      existing[item.job_id] = original
    end
  end

  if #new_items > 0 then
    local new_manifest = {
      run_id = manifest.run_id,
      run_attempt = manifest.run_attempt,
      jobs = new_items,
      count = #new_items
    }
    for job in batch_preparer.prepare(new_manifest, token, transport) do
      local excluded_reason = job.excluded_reason
      if excluded_reason == "source_contains_credentials" or excluded_reason == "source_too_large" or
         excluded_reason == "source_invalid_utf8" or excluded_reason == "source_target_ineligible" or
         excluded_reason == "source_empty" then
        batch_state.register_excluded(run_id, attempt, job)
        dependabot_monitor.health("gateway_worker", run_id .. "/" .. attempt .. "/" .. job.job_id, excluded_reason)
      else
        batch_state.register_job(run_id, attempt, job)
      end
      existing[job.job_id] = job
    end
  end

  local records = {}
  for _, item in ipairs(manifest.jobs) do
    records[item.job_id] = batch_state.get_job(run_id, attempt, item.job_id)
  end

  local db, err = observation_queue.connect()
  if not db then
    error("Failed to connect to database: " .. err)
  end
  local ok, res = pcall(function()
    dependabot_monitor.init(db)
    local stmt = db:prepare("SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE ?")
    local failures = stmt:bind_and_query("s", run_id .. "/" .. attempt .. "/%"):fetch_all()
    stmt:finalize()

    local stmt2 = db:prepare("SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'")
    local credit = stmt2:bind_and_query():fetch_one()
    stmt2:finalize()

    return failures, credit
  end)
  db:close()
  if not ok then
    -- Preserve persisted work; retry after the next verified status.
    return nil, res
  end
  local failures, credit = res[1], res[2]

  local blocked, billing_latest = {}, {}
  for _, row in ipairs(failures) do
    local scope, reason, updated_at = row[1], row[2], row[3]
    local jid = string.match(scope, "([^/]+)$")
    if not records[jid] or records[jid].status ~= "failed" then goto continue end
    local node = (records[jid].job or {}).selected_node
    if reason == "provider_authentication" or reason == "provider_permission" then
      blocked[node] = true
    elseif reason == "provider_billing" then
      billing_latest[node] = math.max(billing_latest[node] or 0, updated_at or 0)
    end
    ::continue::
  end

  local now = os.time()
  local credit_fresh = credit and credit[1] == "ok" and (now - credit[2]) >= 0 and (now - credit[2]) <= 900
  local recovering = {}
  for node, stamp in pairs(billing_latest) do
    if credit_fresh and credit[2] > stamp and not blocked[node] then
      recovering[node] = true
    end
  end
  for node in pairs(billing_latest) do
    if not recovering[node] then
      blocked[node] = true
    end
  end

  if next(recovering) then
    local success, recovery_availability = pcall(transport.available)
    if not success then
      for node in pairs(recovering) do
        blocked[node] = true
      end
    else
      local recovery_ids = recovery_availability.node_ids or {}
      local success, manager = pcall(batch_preparer.load_manager)
      if not success then
        for node in pairs(recovering) do
          blocked[node] = true
        end
      else
        local recovery_space = manager:node_speicherstatus()
        for node in pairs(recovering) do
          local device = recovery_ids[node]
          if recovery_availability[node] ~= true or type(device) ~= "string" or device == "" or
             (function()
               for _, record in pairs(records) do
                 if record.status == "pending" and record.job.selected_node == node and record.job.selected_device_id ~= device then
                   return true
                 end
               end
               return false
             end)() or
             not manager:node_hat_reserve(node, device, recovery_space) then
            blocked[node] = true
          end
        end
      end
    end
  end

  if next(blocked) then
    local success, availability = pcall(transport.available)
    if success and type(availability) == "table" then
      local node_ids = availability.node_ids or {}
      local success, manager = pcall(batch_preparer.load_manager)
      if success then
        local free = manager:node_speicherstatus()
        local candidates = {}
        for _, node in ipairs({ "node1", "node2", "node3", "node4", "node5", "node6" }) do
          if not blocked[node] and availability[node] == true and type(node_ids[node]) == "string" and node_ids[node] ~= "" and manager:node_hat_reserve(node, node_ids[node], free) then
            table.insert(candidates, node)
          end
        end

        local load = {}
        for _, node in ipairs(candidates) do
          load[node] = 0
        end
        for _, record in pairs(records) do
          if record.status == "pending" then
            local node = (record.job or {}).selected_node
            if load[node] then
              load[node] = load[node] + 1
            end
          end
        end

        local has_blocked_pending = false
        for _, record in pairs(records) do
          if record.status == "pending" and blocked[record.job.selected_node] then
            has_blocked_pending = true
            break
          end
        end
        if #candidates == 0 and has_blocked_pending then
          dependabot_monitor.health('gateway_batch', run_id .. '/' .. attempt, 'node_pending_no_eligible_target')
        end

        for _, item in ipairs(manifest.jobs) do
          local jid = item.job_id
          local record = records[jid]
          if record.status ~= "pending" or not blocked[record.job.selected_node] then goto continue end

          local supported = {}
          for _, node in ipairs(candidates) do
            if record.job.source_contract_version ~= 2 or vim.tbl_contains({ "node2", "node3", "node4", "node6" }, node) then
              table.insert(supported, node)
            end
          end
          if #supported == 0 then goto continue end

          local node = supported[1]
          for i = 2, #supported do
            if load[supported[i]] < load[node] then
              node = supported[i]
            end
          end

          local changed = batch_state.reassign_pending(run_id, attempt, jid, node, node_ids[node])
          if changed then
            existing[jid] = changed
            records[jid] = { status = record.status, job = changed }
            load[node] = load[node] + 1
          end
          ::continue::
        end
      end
    end
  end

  rebalance_pending(run_id, attempt, records, transport, blocked)

  for jid, record in pairs(records) do
    if record.status == "pending" then
      existing[jid] = record.job
    end
  end

  local groups = {}
  for _, item in ipairs(manifest.jobs) do
    local jid = item.job_id
    local record = records[jid]
    if record.status ~= "pending" and not (vim.tbl_contains({ "completed", "failed" }, record.status) and not record.released) then
      local node = record.job.selected_node
      if not groups[node] then groups[node] = {} end
      table.insert(groups[node], jid)
    end
  end

  local function reconcile_group(ids)
    local results = {}
    for _, jid in ipairs(ids) do
      local record = batch_executor.execute_or_resume(run_id, attempt, existing[jid], transport)
      table.insert(results, { jid = jid, record = record })
    end
    return results
  end

  if next(groups) then
    local futures = {}
    for _, ids in pairs(groups) do
      table.insert(futures, coroutine.wrap(function()
        coroutine.yield(reconcile_group(ids))
      end))
    end
    local max_workers = math.min(6, #futures)
    local active = {}
    local results = {}

    while #futures > 0 or #active > 0 do
      while #active < max_workers and #futures > 0 do
        local co = table.remove(futures, 1)
        table.insert(active, co)
        co()
      end
      for i = #active, 1, -1 do
        local co = active[i]
        if coroutine.status(co) == "dead" then
          local res = { co() }
          for _, r in ipairs(res) do
            table.insert(results, r)
          end
          table.remove(active, i)
        end
      end
      if #active > 0 then
        -- Yield to allow other coroutines to run
        coroutine.yield()
      end
    end

    for _, result in ipairs(results) do
      records[result.jid] = result.record
    end
  end

  local busy = {}
  for _, record in pairs(records) do
    local status = record.status
    if status == "submitted" or status == "unknown" or
       (vim.tbl_contains({ "completed", "failed" }, status) and not record.released) then
      busy[record.job.selected_node] = true
    end
  end
  for node in pairs(blocked) do
    busy[node] = true
  end

  local candidates = {}
  for _, item in ipairs(manifest.jobs) do
    local jid = item.job_id
    if records[jid].status == "pending" and not busy[records[jid].job.selected_node] then
      busy[records[jid].job.selected_node] = true
      table.insert(candidates, jid)
    end
  end

  local function submit(jid)
    return jid, batch_executor.execute_or_resume(run_id, attempt, existing[jid], transport)
  end

  if #candidates > 0 then
    local futures = {}
    for _, jid in ipairs(candidates) do
      table.insert(futures, coroutine.wrap(function()
        coroutine.yield(submit(jid))
      end))
    end
    local max_workers = math.min(6, #futures)
    local active = {}

    while #futures > 0 or #active > 0 do
      while #active < max_workers and #futures > 0 do
        local co = table.remove(futures, 1)
        table.insert(active, co)
        co()
      end
      for i = #active, 1, -1 do
        local co = active[i]
        if coroutine.status(co) == "dead" then
          local jid, record = co()
          records[jid] = record
          table.remove(active, i)
        end
      end
      if #active > 0 then
        coroutine.yield()
      end
    end
  end

  local result = {}
  for _, item in ipairs(manifest.jobs) do
    table.insert(result, records[item.job_id])
  end
  return result
end

return {
  process = process
}
