#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "1bb42a82ce55da6e6c6a1e3c50bb093d88d884e717dd2d6751feafb924eb43fe", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "ruby"}
# batch_coordinator.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Resume a validated Actions batch without changing node identity on retry.

require 'concurrent'
require 'time'

require_relative 'batch_executor'
require_relative 'batch_preparer'
require_relative 'batch_state'
require_relative 'dependabot_monitor'
require_relative 'observation_queue'
require_relative 'github_actions_inbox'

LAST_REBALANCE = {}

def rebalance_pending(run_id, attempt, records, transport, blocked)
  # Balance only unclaimed work across freshly verified devices and reserves.
  now = Time.now.to_f
  key = [run_id, attempt]
  return if now - (LAST_REBALANCE[key] || Float::INFINITY) < 60
  LAST_REBALANCE[key] = now
  pending = records.values.select { |record| record['status'] == 'pending' }
  return if pending.empty?
  begin
    availability = transport.available
    node_ids = availability['node_ids'] || {}
    manager = batch_preparer.load_manager
    free = manager.node_speicherstatus
    supported = %w[node1 node2 node3 node4 node5 node6].select do |n|
      !blocked.include?(n) &&
        availability[n] == true &&
        node_ids[n].is_a?(String) &&
        !node_ids[n].empty? &&
        manager.node_hat_reserve(n, node_ids[n], free)
    end
    if supported.empty?
      dependabot_monitor.health('gateway_batch', "#{run_id}/#{attempt}", 'node_pending_no_eligible_target')
      return
    end
    counts = supported.each_with_object({}) do |node, hash|
      hash[node] = records.values.count do |r|
        r['job']['selected_node'] == node
      end
    end
    source_counts = {}
    records.values.each do |record|
      job = record['job'] || {}
      sha = job['source_sha256']
      source_counts[sha] += 1 if sha
    end
    pending.each do |record|
      job = record['job']
      old = job['selected_node']
      text = job['source_text']
      next unless text.is_a?(String)
      weight = text.encode('utf-8').bytesize * (source_counts[job['source_sha256']] || 1)
      choices = %w[node1 node2 node3 node4 node5 node6]
      eligible = choices.select do |node|
        supported.include?(node) && (
          job['source_contract_version'] != 2 || %w[node2 node3 node4 node6].include?(node)
        )
      end
      next if eligible.empty?
      target = eligible.min_by { |node| counts[node] }
      current_valid = old && eligible.include?(old) && job['selected_device_id'] == node_ids[old]
      if current_valid && (target == old || counts[old] <= counts[target] + 1)
        next
      end
      moved = batch_state.reassign_pending(run_id, attempt, job['job_id'], target, node_ids[target])
      if moved
        counts[old] -= 1 if counts[old]
        counts[target] += 1
        record['job'] = moved
      end
    end
  rescue StandardError => e
    dependabot_monitor.health('gateway_batch', "#{run_id}/#{attempt}", 'node_pending_rebalance_unavailable')
    return # Preserve persisted work; retry after the next verified status.
  end
end

def process(manifest, token, transport)
  # Prepare each new job once and reconcile all attempts using durable state.
  #
  # The caller supplies a previously authenticated request and must deliver
  # persisted results to its runner. This function does not publish results.
  github_actions_inbox.validate_jobs(manifest['jobs'], manifest['count'])
  batch_state.register_batch(manifest)
  run_id = manifest['run_id']
  attempt = manifest['run_attempt']
  existing = {}
  new_items = []
  manifest['jobs'].each do |item|
    record = batch_state.get_job(run_id, attempt, item['job_id'])
    if record.nil?
      new_items << item
    else
      original = record['job']
      if %w[source_contains_credentials source_too_large source_invalid_utf8 source_target_ineligible source_empty].include?(original['excluded_reason'])
        dependabot_monitor.health('gateway_worker', "#{run_id}/#{attempt}/#{item['job_id']}", original['excluded_reason'])
      end
      %w[source_sha256 source_language target_language].each do |key|
        if original[key] != item[key]
          raise ArgumentError, 'persisted job does not match request'
        end
      end
      existing[item['job_id']] = original
    end
  end
  unless new_items.empty?
    new_manifest = manifest.merge('jobs' => new_items)
    batch_preparer.prepare(new_manifest, token, transport).each do |job|
      if %w[source_contains_credentials source_too_large source_invalid_utf8 source_target_ineligible source_empty].include?(job['excluded_reason'])
        batch_state.register_excluded(run_id, attempt, job)
        dependabot_monitor.health('gateway_worker', "#{run_id}/#{attempt}/#{job['job_id']}", job['excluded_reason'])
      else
        batch_state.register_job(run_id, attempt, job)
      end
      existing[job['job_id']] = job
    end
  end
  # A node has limited concurrent slots shared with the ordinary manager.
  # Reconcile existing submissions first; keep one batch attempt per node
  # active at a time so a large manifest does not overwhelm it.
  records = {}
  manifest['jobs'].each do |item|
    records[item['job_id']] = batch_state.get_job(run_id, attempt, item['job_id'])
  end
  # A definite provider failure blocks only that node for this run. Reassign
  # exclusively never-claimed jobs to other device-bound nodes with reserve.
  observation_queue.connect do |db|
    dependabot_monitor.init(db)
    failures = db.execute("SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE ?", "#{run_id}/#{attempt}/%").to_a
    credit = db.execute("SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'").first
    blocked = Set.new
    billing_latest = {}
    failures.each do |scope, reason, updated_at|
      jid = scope.split('/').last
      next unless records[jid] && records[jid]['status'] == 'failed'
      node = records[jid]['job']['selected_node']
      if %w[provider_authentication provider_permission].include?(reason)
        blocked.add(node)
      elsif reason == 'provider_billing'
        billing_latest[node] = [billing_latest[node] || 0, updated_at || 0].max
      end
    end
    now = Time.now.to_i
    credit_fresh = credit && credit[0] == 'ok' && (0..900).include?(now - credit[1])
    recovering = billing_latest.select do |node, stamp|
      credit_fresh && credit[1] > stamp && !blocked.include?(node)
    end.keys.to_set
    blocked.merge(billing_latest.keys - recovering)
    unless recovering.empty?
      # Gateway credit does not prove a node's credentials share that account.
      # Allow at most one unclaimed job per live, capacity-checked node; a new
      # billing failure blocks that node until a newer positive credit check.
      begin
        recovery_availability = transport.available
        recovery_ids = recovery_availability['node_ids'] || {}
        manager = batch_preparer.load_manager
        recovery_space = manager.node_speicherstatus
        recovering.each do |node|
          device = recovery_ids[node]
          if recovery_availability[node] != true ||
             !device.is_a?(String) ||
             device.empty? ||
             records.values.any? do |record|
               record['status'] == 'pending' &&
                 record['job']['selected_node'] == node &&
                 record['job']['selected_device_id'] != device
             end ||
             !manager.node_hat_reserve(node, device, recovery_space)
            blocked.add(node)
          end
        end
      rescue StandardError
        blocked.merge(recovering)
      end
    end
    unless blocked.empty?
      begin
        availability = transport.available
        node_ids = availability['node_ids'] || {}
        manager = batch_preparer.load_manager
        free = manager.node_speicherstatus
        candidates = %w[node1 node2 node3 node4 node5 node6].select do |node|
          !blocked.include?(node) &&
            availability[node] == true &&
            node_ids[node].is_a?(String) &&
            !node_ids[node].empty? &&
            manager.node_hat_reserve(node, node_ids[node], free)
        end
        load = candidates.each_with_object({}) do |node, hash|
          hash[node] = records.values.count do |record|
            record['status'] == 'pending' && record['job']['selected_node'] == node
          end
        end
        if candidates.empty? && records.values.any? do |record|
                                 record['status'] == 'pending' && blocked.include?(record['job']['selected_node'])
                               end
          dependabot_monitor.health('gateway_batch', "#{run_id}/#{attempt}", 'node_pending_no_eligible_target')
        end
        manifest['jobs'].each do |item|
          jid = item['job_id']
          record = records[jid]
          next unless record['status'] == 'pending' && blocked.include?(record['job']['selected_node'])
          supported = candidates.select do |node|
            record['job']['source_contract_version'] != 2 || %w[node2 node3 node4 node6].include?(node)
          end
          next if supported.empty?
          node = supported.min_by { |n| load[n] }
          changed = batch_state.reassign_pending(run_id, attempt, jid, node, node_ids[node])
          if changed
            existing[jid] = changed
            records[jid] = record.merge('job' => changed)
            load[node] += 1
          end
        end
      rescue StandardError
        # Keep blocked pending jobs and retry after the next health check.
      end
    end
    rebalance_pending(run_id, attempt, records, transport, blocked)
    records.each do |jid, record|
      existing[jid] = record['job'] if record['status'] == 'pending'
    end
    # Reconcile separate nodes concurrently, while preserving per-node ordering.
    groups = {}
    manifest['jobs'].each do |item|
      jid = item['job_id']
      if !%w[pending].include?(records[jid]['status']) && 
         !(%w[completed failed].include?(records[jid]['status']) && !records[jid]['released'])
        node = records[jid]['job']['selected_node']
        groups[node] ||= []
        groups[node] << jid
      end
    end
    def reconcile_group(ids, run_id, attempt, existing, transport)
      ids.map do |jid|
        [jid, batch_executor.execute_or_resume(run_id, attempt, existing[jid], transport)]
      end
    end
    unless groups.empty?
      pool = Concurrent::ThreadPoolExecutor.new(
        min_threads: 1,
        max_threads: [6, groups.size].min,
        max_queue: 0
      )
      futures = groups.values.map do |ids|
        Concurrent::Future.execute(executor: pool) do
          reconcile_group(ids, run_id, attempt, existing, transport)
        end
      end
      futures.each_with_index do |future, i|
        result = future.value
        result.each do |jid, record|
          records[jid] = record
        end
      end
      pool.shutdown
      pool.wait_for_termination
    end
    busy = records.values.select do |record|
      %w[submitted unknown].include?(record['status']) ||
        (%w[completed failed].include?(record['status']) && !record['released'])
    end.map { |record| record['job']['selected_node'] }.to_set
    busy.merge(blocked)
    # Claim at most one pending job per free node, then submit nodes in parallel.
    candidates = []
    manifest['jobs'].each do |item|
      jid = item['job_id']
      next unless records[jid]['status'] == 'pending'
      node = records[jid]['job']['selected_node']
      next if busy.include?(node)
      busy.add(node)
      candidates << jid
    end
    def submit(jid, run_id, attempt, existing, transport)
      [jid, batch_executor.execute_or_resume(run_id, attempt, existing[jid], transport)]
    end
    unless candidates.empty?
      pool = Concurrent::ThreadPoolExecutor.new(
        min_threads: 1,
        max_threads: [6, candidates.size].min,
        max_queue: 0
      )
      futures = candidates.map do |jid|
        Concurrent::Future.execute(executor: pool) do
          submit(jid, run_id, attempt, existing, transport)
        end
      end
      futures.each do |future|
        jid, record = future.value
        records[jid] = record
      end
      pool.shutdown
      pool.wait_for_termination
    end
  end
  manifest['jobs'].map { |item| records[item['job_id']] }
end
