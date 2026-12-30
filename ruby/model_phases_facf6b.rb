#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "b0072c48de8752af4583f225c69b7c4c0d701845260461b2b0a9b76ffb3151d5", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "ruby"}
# model_phases.py — portiert nach ruby
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

# Configured translation model chains for each execution phase.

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
end

def can_retry_failed(entry, phase, now = nil)
  return false unless entry.is_a?(Hash) && entry.fetch('status', nil) == 'failed'

  job = entry.fetch('job', nil)
  return false unless job.is_a?(Hash)

  old = job.fetch('model_phase', nil)
  return true if [['external', 'hybrid'], ['hybrid', 'local']].include?([old, phase])

  failed_at = entry.fetch('failed_at', nil)
  retryable_capacity = entry.fetch('failure_reason', nil) == 'worker_capacity'
  return false unless old == phase && (phase == 'local' || retryable_capacity)
  return false unless failed_at.is_a?(Integer) || failed_at.is_a?(Float)

  (now.nil? ? Time.now.to_f : now) - failed_at >= 300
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
      totals[key] += result.fetch(key, 0)
    end
    unassigned += result.fetch('nicht_zugeordnet', 0)
  end

  finish = lambda do
    unresolved = 0
    pending = state.fetch(pending_collection, {})
    pending.each_value do |entry|
      next unless entry.is_a?(Hash) && entry.fetch('job', nil).is_a?(Hash)

      job = entry.fetch('job')
      next unless job.fetch('model_cycle', nil) == cycle.fetch('start')

      unless entry.fetch('status', nil) == 'completed' &&
             python_truthy?(entry.fetch('accepted', nil))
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

  idle_rounds = 0
  while clock.call < cycle.fetch('ende')
    started = 0

    %w[external hybrid].each do |phase|
      cycle.fetch('nodes').each do |node|
        return finish.call if clock.call >= cycle.fetch('ende')

        status = cycle.fetch('status')
        status[node] = {} unless status.key?(node)
        node_state = status.fetch(node)

        next if python_truthy?(node_state.fetch("#{phase}_finished", nil))
        next if phase == 'hybrid' &&
                !python_truthy?(node_state.fetch('external_finished', nil))

        result = run_pass.call(node, phase, cycle.fetch('ende'))
        started += result.fetch('gestartet', 0)
        add.call(result)
        return finish.call if python_truthy?(result.fetch('zeitfenster_abgelaufen', nil))

        unless python_truthy?(result.fetch('node_nicht_verfuegbar', nil))
          finish_phase(node_state, phase)
          save.call(state)
        end
      end
    end

    progress = 0
    failed = false
    cycle.fetch('nodes').each do |node|
      break if clock.call >= cycle.fetch('ende')

      node_state = cycle.fetch('status').fetch(node, {})
      next unless (local_nodes.include?(node) || repeat_external.include?(node)) &&
                  python_truthy?(node_state.fetch('hybrid_finished', nil))

      phase = local_nodes.include?(node) ? 'local' : 'external'
      result = run_pass.call(node, phase, cycle.fetch('ende'))
      started += result.fetch('gestartet', 0)
      add.call(result)
      progress += result.fetch('erzeugt', 0)
      failed ||= python_truthy?(result.fetch('verworfen', nil)) ||
                 python_truthy?(result.fetch('node_nicht_verfuegbar', nil))
      return finish.call if python_truthy?(result.fetch('zeitfenster_abgelaufen', nil))
    end

    idle_rounds = 0 if progress.positive?
    unless progress.positive?
      # Ignore historical failures. Allow one further pass for late results.
      idle_rounds = started.zero? ? idle_rounds + 1 : 0
      break if idle_rounds >= 2

      if started.zero?
        sleep.call([15, [0, cycle.fetch('ende') - clock.call].max].min)
        next
      end

      remaining = cycle.fetch('ende') - clock.call
      break if remaining <= 0

      sleep.call([30, remaining].min)
    end
  end

  finish.call
end
