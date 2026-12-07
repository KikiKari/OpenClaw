#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "d51da4312db97e49db7ab5935b50871d3945d990e9660b6dadb07285458570c9", "source_sha256": "8433e8b6652ce97c3daee526460ec8c2bb5839ae062cfd9e2f5f0c529b0a3bec", "target_language": "ruby"}
# model_phases.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-06 durch ABSTRACTIONS_MANAGER.py

# Configured translation model chains for each execution phase.

PHASE_MODELS = {
  "external" => [
    "openrouter/deepseek/deepseek-v4.1-flash-1017",
    "openrouter/z-ai/glm-5.3",
    "openrouter/qwen/qwen3-coder-next",
    "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
    "openai/gpt-6-luna", "openrouter/auto"
  ],
  "hybrid" => [
    "openrouter/z-ai/glm-5.3",
    "openrouter/deepseek/deepseek-v4.1-flash-1017",
    "openrouter/qwen/qwen3-coder-next",
    "ollama/ministral-3:14b", "ollama/gemma4:12b",
    "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
    "openai/gpt-6-luna", "openrouter/auto"
  ],
  "local" => [
    "ollama/ministral-3:14b", "ollama/gemma4:12b", "ollama/qwen3:8b",
    "ollama/ministral-3:8b"
  ]
}.freeze

def models_for_phase(phase, override = nil)
  raise ArgumentError, "unknown translation phase" unless PHASE_MODELS.key?(phase)
  override ? [override] : PHASE_MODELS[phase].dup
end

def next_phase(node_state, cycle_end, now)
  # Return the next eligible phase for a node within a single cycle.
  #
  # The caller persists node_state and only records a phase after its pass has
  # finished. Unknown in-flight attempts are reconciled by the transport, not
  # by this scheduler.
  return nil if now >= cycle_end
  return "external" unless node_state["external_finished"]
  return "hybrid" unless node_state["hybrid_finished"]
  "local"
end

def finish_phase(node_state, phase)
  # Mark an external or hybrid pass complete, including terminal failure.
  case phase
  when "external"
    node_state["external_finished"] = true
  when "hybrid"
    raise ArgumentError, "external phase has not finished" unless node_state["external_finished"]
    node_state["hybrid_finished"] = true
  when "local"
    # local phase doesn't need marking in node_state based on original logic
  else
    raise ArgumentError, "unknown translation phase"
  end
end

def can_retry_failed(entry, phase, now = nil)
  return false unless entry.is_a?(Hash) && entry['status'] == 'failed'
  
  job = entry['job']
  return false unless job.is_a?(Hash)
  
  old = job['model_phase']
  return true if [['external', 'hybrid'], ['hybrid', 'local']].include?([old, phase])

  failed_at = entry['failed_at']
  # A capacity rejection happens before a worker is started. Once the
  # rejected attempt has been released by the transport it can be retried
  # in the same phase after the normal cooldown.
  retryable_capacity = entry['failure_reason'] == 'worker_capacity'
  
  current_time = now || Time.now.to_f
  
  (old == phase && (phase == 'local' || retryable_capacity) &&
   failed_at.is_a?(Numeric) &&
   (current_time - failed_at >= 300))
end

def run_gateway_cycle(state, nodes, local_nodes, run_pass, save, 
                      clock: -> { Time.now.to_f }, 
                      sleep: ->(s) { sleep(s) }, 
                      duration: 6 * 60 * 60,
                      pending_collection: 'auftraege', 
                      priority: nil)
  # Run resumable per-node passes, then local passes within the cycle.
  #
  # A pass callback returns counters plus optional ``node_nicht_verfuegbar``
  # and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
  # identities remain owned by the manager/transport, not this scheduler.
  
  raise ArgumentError, 'cycle duration must be positive' if duration <= 0
  
  now = clock.call
  cycle = state['modellzyklus']
  
  if !cycle.is_a?(Hash) || now >= (cycle['ende'] || 0)
    cycle = {
      'start' => now,
      'ende' => now + duration,
      'nodes' => nodes.uniq,
      'status' => {}
    }
    cycle['prioritaet'] = priority if priority
    state['modellzyklus'] = cycle
    save.call(state)
  end

  totals = { 'erzeugt' => 0, 'uebersprungen' => 0, 'verworfen' => 0, 'dateien' => 0 }
  unassigned = 0

  # Helper to add results to totals
  add_result = lambda do |result|
    totals.each_key { |key| totals[key] += result[key] || 0 }
    unassigned += result['nicht_zugeordnet'] || 0
  end

  # Helper to finalize totals
  finish = lambda do
    unresolved = 0
    pending_data = state[pending_collection] || {}
    pending_data.each_value do |entry|
      next unless entry.is_a?(Hash) && entry['job'].is_a?(Hash)
      
      job = entry['job']
      next if job['model_cycle'] != cycle['start']
      
      if entry['status'] != 'completed' || !entry['accepted']
        unresolved += 1
      end
    end

    unfinished_nodes = cycle['nodes'].count do |node|
      node_status = cycle['status'][node] || {}
      !['external', 'hybrid'].all? { |p| node_status["#{p}_finished"] }
    end

    totals['verworfen'] = unassigned + unresolved + unfinished_nodes
    totals
  end

  while clock.call < cycle['ende']
    ['external', 'hybrid'].each do |phase|
      cycle['nodes'].each do |node|
        return finish.call if clock.call >= cycle['ende']

        cycle['status'][node] ||= {}
        node_state = cycle['status'][node]

        next if node_state["#{phase}_finished"]
        next if phase == 'hybrid' && !node_state['external_finished']

        result = run_pass.call(node, phase, cycle['ende'])
        add_result.call(result)

        return finish.call if result['zeitfenster_abgelaufen']

        if !result['node_nicht_verfuegbar'] && (result['gestartet'] || 1) > 0
          finish_phase(node_state, phase)
          save.call(state)
        end
      end
    end

    progress = 0
    failed = false

    cycle['nodes'].each do |node|
      break if clock.call >= cycle['ende']
      next if !local_nodes.include?(node) || !cycle['status'].dig(node, 'hybrid_finished')

      result = run_pass.call(node, 'local', cycle['ende'])
      add_result.call(result)
      progress += result['erzeugt'] || 0
      failed ||= (result['verworfen'] || result['node_nicht_verfuegbar'])
      
      return finish.call if result['zeitfenster_abgelaufen']
    end

    if progress == 0
      pending_data = state[pending_collection] || {}
      pending = pending_data.values.any? do |entry|
        entry.is_a?(Hash) && 
        entry['status'] == 'failed' && 
        entry['job'].is_a?(Hash) && 
        ['external', 'hybrid', 'local'].include?(entry['job']['model_phase']) && 
        entry['failed_at'].is_a?(Numeric) && 
        entry['failed_at'] >= cycle['start']
      end

      # A missing node is retained as unfinished, but must not hold the
      # manager lock for hours when no runnable work remains.
      unless failed || pending
        break
      end

      remaining = cycle['ende'] - clock.call
      break if remaining <= 0
      sleep.call([300, remaining].min)
    end
  end

  finish.call
end
