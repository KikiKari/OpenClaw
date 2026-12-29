#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "0fa1dbc8ea6dcd45f8051fdc2bf344a67bddb5b11f6ddc81576fd4d363700b13", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "ruby"}
# model_phases.py — portiert nach ruby
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

PHASE_MODELS = {
  'external' => [
    'openrouter/deepseek/deepseek-v4.1-flash-1017',
    'openrouter/z-ai/glm-5.3',
    'openrouter/qwen/qwen3-coder-next',
    'openai/gpt-6-luna'
  ].freeze,
  'hybrid' => [
    'ollama/gemma4:12b',
    'ollama/qwen3.5:9b',
    'openai/gpt-6-luna',
    'openrouter/auto-code'
  ].freeze,
  'local' => [
    'ollama/mimo-v2.6:9b',
    'ollama/qwen3.5:9b',
    'ollama/gemma4:12b',
    'ollama/qwen3.5:4b',
    'ollama/gemma4:e4b'
  ].freeze
}.freeze

def python_truthy?(value)
  return false if value.nil? || value == false
  return false if value.is_a?(Numeric) && value == 0
  return false if value.is_a?(String) && value.empty?
  return false if (value.is_a?(Array) || value.is_a?(Hash)) && value.empty?

  true
end

def python_number(value)
  return 1 if value == true
  return 0 if value == false

  value
end

def numeric_time?(value)
  value.is_a?(Integer) || value.is_a?(Float)
end

def models_for_phase(phase, override = nil)
  raise ArgumentError, 'unknown translation phase' unless PHASE_MODELS.key?(phase)

  python_truthy?(override) ? [override] : PHASE_MODELS.fetch(phase).dup
end

def next_phase(node_state, cycle_end, now)
  return nil if now >= cycle_end
  return 'external' unless python_truthy?(node_state.fetch('external_finished', nil))
  return 'hybrid' unless python_truthy?(node_state.fetch('hybrid_finished', nil))

  'local'
end

def finish_phase(node_state, phase)
  if phase == 'external'
    node_state['external_finished'] = true
  elsif phase == 'hybrid'
    unless python_truthy?(node_state.fetch('external_finished', nil))
      raise ArgumentError, 'external phase has not finished'
    end

    node_state['hybrid_finished'] = true
  elsif phase != 'local'
    raise ArgumentError, 'unknown translation phase'
  end

  nil
end

def can_retry_failed(entry, phase, now = nil)
  return false unless entry.is_a?(Hash) && entry.fetch('status', nil) == 'failed'

  job = entry.fetch('job', nil)
  return false unless job.is_a?(Hash)

  old = job.fetch('model_phase', nil)
  return true if (old == 'external' && phase == 'hybrid') ||
                 (old == 'hybrid' && phase == 'local')

  failed_at = entry.fetch('failed_at', nil)
  retryable_capacity = entry.fetch('failure_reason', nil) == 'worker_capacity'
  return false unless old == phase && (phase == 'local' || retryable_capacity)
  return false unless numeric_time?(failed_at)

  current_time = now.nil? ? Time.now.to_f : now
  current_time - failed_at >= 300
end

def run_gateway_cycle(state, nodes, local_nodes, run_pass, save,
                      clock: -> { Time.now.to_f },
                      sleep: ->(seconds) { Kernel.sleep(seconds) },
                      duration: 6 * 60 * 60,
                      pending_collection: 'auftraege',
                      priority: nil,
                      repeat_external: [])
  raise ArgumentError, 'cycle duration must be positive' unless duration > 0

  now = clock.call
  cycle = state.fetch('modellzyklus', nil)
  unless cycle.is_a?(Hash) && now < cycle.fetch('ende', 0)
    cycle = {
      'start' => now,
      'ende' => now + duration,
      'nodes' => nodes.uniq,
      'status' => {}
    }
    cycle['prioritaet'] = priority unless priority.nil?
    state['modellzyklus'] = cycle
    save.call(state)
  end

  totals = {
    'erzeugt' => 0,
    'uebersprungen' => 0,
    'verworfen' => 0,
    'dateien' => 0
  }
  unassigned = 0

  add = lambda do |result|
    totals.each_key do |key|
      totals[key] += python_number(result.fetch(key, 0))
    end
    unassigned += python_number(result.fetch('nicht_zugeordnet', 0))
  end

  finish = lambda do
    unresolved = 0
    state.fetch(pending_collection, {}).values.each do |entry|
      next unless entry.is_a?(Hash) && entry.fetch('job', nil).is_a?(Hash)

      job = entry.fetch('job')
      next unless job.fetch('model_cycle', nil) == cycle.fetch('start')

      if entry.fetch('status', nil) != 'completed' ||
         !python_truthy?(entry.fetch('accepted', nil))
        unresolved += 1
      end
    end

    unfinished_nodes = cycle.fetch('nodes').count do |node|
      node_state = cycle.fetch('status').fetch(node, {})
      %w[external hybrid].any? do |phase|
        !python_truthy?(node_state.fetch("#{phase}_finished", nil))
      end
    end

    totals['verworfen'] = unassigned + unresolved + unfinished_nodes
    totals
  end

  while clock.call < cycle.fetch('ende')
    %w[external hybrid].each do |phase|
      cycle.fetch('nodes').each do |node|
        return finish.call if clock.call >= cycle.fetch('ende')

        status = cycle.fetch('status')
        unless status.key?(node)
          status[node] = {}
        end
        node_state = status.fetch(node)

        next if python_truthy?(node_state.fetch("#{phase}_finished", nil))
        if phase == 'hybrid' && !python_truthy?(node_state.fetch('external_finished', nil))
          next
        end

        result = run_pass.call(node, phase, cycle.fetch('ende'))
        add.call(result)
        return finish.call if python_truthy?(result.fetch('zeitfenster_abgelaufen', nil))

        started = result.fetch('gestartet', 1)
        if !python_truthy?(result.fetch('node_nicht_verfuegbar', nil)) &&
           python_number(started) > 0
          finish_phase(node_state, phase)
          save.call(state)
        end
      end
    end

    progress = 0
    failed = false

    cycle.fetch('nodes').each do |node|
      break if clock.call >= cycle.fetch('ende')

      eligible = (local_nodes.include?(node) || repeat_external.include?(node)) &&
                 python_truthy?(
                   cycle.fetch('status').fetch(node, {}).fetch('hybrid_finished', nil)
                 )
      next unless eligible

      phase = local_nodes.include?(node) ? 'local' : 'external'
      result = run_pass.call(node, phase, cycle.fetch('ende'))
      add.call(result)
      progress += python_number(result.fetch('erzeugt', 0))
      failed ||= python_truthy?(result.fetch('verworfen', nil)) ||
                 python_truthy?(result.fetch('node_nicht_verfuegbar', nil))
      return finish.call if python_truthy?(result.fetch('zeitfenster_abgelaufen', nil))
    end

    if progress == 0
      pending = state.fetch(pending_collection, {}).values.any? do |entry|
        entry.is_a?(Hash) &&
          entry.fetch('status', nil) == 'failed' &&
          entry.fetch('job', nil).is_a?(Hash) &&
          %w[external hybrid local].include?(entry.fetch('job').fetch('model_phase', nil)) &&
          numeric_time?(entry.fetch('failed_at', nil)) &&
          entry.fetch('failed_at') >= cycle.fetch('start')
      end

      # A missing node is retained as unfinished, but must not hold the
      # manager lock for hours when no runnable work remains.
      unless failed || pending
        break
      end

      remaining = cycle.fetch('ende') - clock.call
      break if remaining <= 0

      sleep.call([300, remaining].min)
    end
  end

  finish.call
end
