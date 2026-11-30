#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "41371563c9e6b2ac25c17a75760deeeb3dbd882c80363421d737392a7f2a8ff8", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "ruby"}
# model_phases.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

# Configured translation model chains for each execution phase.

PHASE_MODELS = {
  "external" => [
    "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
    "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
    "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
    "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
    "openrouter/auto",
  ],
  "hybrid" => [
    "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
    "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
    "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
    "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
    "ollama/nemotron-3-nano:4b", "openrouter/auto",
  ],
  "local" => [
    "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
    "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
    "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
    "ollama/llama3.2:3b",
  ],
}.freeze

def models_for_phase(phase, override = nil)
  unless PHASE_MODELS.key?(phase)
    raise ArgumentError, "unknown translation phase"
  end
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
    # nothing to do
  else
    raise ArgumentError, "unknown translation phase"
  end
end

def can_retry_failed(entry, phase, now = nil)
  return false unless entry.is_a?(Hash) && entry["status"] == "failed"
  job = entry["job"]
  return false unless job.is_a?(Hash)
  old = job["model_phase"]
  return true if [["external", "hybrid"], ["hybrid", "local"]].include?([old, phase])
  failed_at = entry["failed_at"]
  # Capacity rejection occurs before worker execution; retry after cooldown.
  retryable_capacity = entry["failure_reason"] == "worker_capacity"
  now ||= Time.now.to_f
  old == phase && (phase == "local" || retryable_capacity) &&
    failed_at.is_a?(Numeric) && !failed_at.is_a?(TrueClass) && !failed_at.is_a?(FalseClass) &&
    now - failed_at >= 300
end

def run_gateway_cycle(state, nodes, local_nodes, run_pass, save,
                      clock: -> { Time.now.to_f }, sleep: ->(duration) { Kernel.sleep(duration) },
                      duration: 6 * 60 * 60, pending_collection: "auftraege", priority: nil)
  # Run resumable per-node passes, then local passes within the cycle.
  #
  # A pass callback returns counters plus optional ``node_nicht_verfuegbar``
  # and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
  # identities remain owned by the manager/transport, not this scheduler.
  raise ArgumentError, "cycle duration must be positive" if duration <= 0
  
  now = clock.call
  cycle = state["modellzyklus"]
  if !cycle.is_a?(Hash) || now >= cycle["ende"].to_f
    cycle = {
      "start" => now,
      "ende" => now + duration,
      "nodes" => nodes.uniq,
      "status" => {}
    }
    cycle["prioritaet"] = priority if priority
    state["modellzyklus"] = cycle
    save.call(state)
  end
  
  totals = {"erzeugt" => 0, "uebersprungen" => 0, "verworfen" => 0, "dateien" => 0}
  unassigned = 0
  
  add = ->(result) do
    totals.keys.each { |key| totals[key] += result[key].to_i }
    unassigned += result["nicht_zugeordnet"].to_i
  end
  
  finish = -> do
    unresolved = 0
    (state[pending_collection] || {}).each_value do |entry|
      next unless entry.is_a?(Hash) && entry["job"].is_a?(Hash)
      job = entry["job"]
      next unless job["model_cycle"] == cycle["start"]
      next if entry["status"] == "completed" && entry["accepted"]
      unresolved += 1
    end
    
    unfinished_nodes = cycle["nodes"].count do |node|
      status = cycle["status"][node] || {}
      !status["external_finished"] || !status["hybrid_finished"]
    end
    
    totals["verworfen"] = unassigned + unresolved + unfinished_nodes
    totals
  end
  
  while clock.call < cycle["ende"]
    ["external", "hybrid"].each do |phase|
      cycle["nodes"].each do |node|
        break if clock.call >= cycle["ende"]
        
        node_state = cycle["status"][node] ||= {}
        next if node_state["#{phase}_finished"]
        next if phase == "hybrid" && !node_state["external_finished"]
        
        result = run_pass.call(node, phase, cycle["ende"])
        add.call(result)
        return finish.call if result["zeitfenster_abgelaufen"]
        
        unless result["node_nicht_verfuegbar"] || result["gestartet"].to_i <= 0
          finish_phase(node_state, phase)
          save.call(state)
        end
      end
    end
    
    progress = 0
    failed = false
    
    cycle["nodes"].each do |node|
      break if clock.call >= cycle["ende"]
      next unless local_nodes.include?(node) && cycle["status"][node]&.[]("hybrid_finished")
      
      result = run_pass.call(node, "local", cycle["ende"])
      add.call(result)
      progress += result["erzeugt"].to_i
      failed |= !!result["verworfen"] || !!result["node_nicht_verfuegbar"]
      return finish.call if result["zeitfenster_abgelaufen"]
    end
    
    unless progress.positive?
      pending = (state[pending_collection] || {}).any? do |_, entry|
        entry.is_a?(Hash) && entry["status"] == "failed" &&
          entry["job"].is_a?(Hash) &&
          ["external", "hybrid", "local"].include?(entry["job"]["model_phase"]) &&
          entry["failed_at"].is_a?(Numeric) &&
          entry["failed_at"] >= cycle["start"]
      end
      
      # A missing node is retained as unfinished, but must not hold the
      # manager lock for hours when no runnable work remains.
      break unless failed || pending
      
      remaining = cycle["ende"] - clock.call
      break if remaining <= 0
      
      sleep.call([300, remaining].min)
    end
  end
  
  finish.call
end
