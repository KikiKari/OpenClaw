"""Configured translation model chains for each execution phase."""

import time

PHASE_MODELS = {
    "external": (
        "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
        "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
        "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
        "openrouter/auto",
    ),
    "hybrid": (
        "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/nemotron-3-nano:4b", "openrouter/auto",
    ),
    "local": (
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
        "ollama/llama3.2:3b",
    ),
}


def models_for_phase(phase, override=None):
    if phase not in PHASE_MODELS:
        raise ValueError("unknown translation phase")
    return [override] if override else list(PHASE_MODELS[phase])


def next_phase(node_state, cycle_end, now):
    """Return the next eligible phase for a node within a single cycle.

    The caller persists node_state and only records a phase after its pass has
    finished. Unknown in-flight attempts are reconciled by the transport, not
    by this scheduler.
    """
    if now >= cycle_end:
        return None
    if not node_state.get("external_finished"):
        return "external"
    if not node_state.get("hybrid_finished"):
        return "hybrid"
    return "local"


def finish_phase(node_state, phase):
    """Mark an external or hybrid pass complete, including terminal failure."""
    if phase == "external":
        node_state["external_finished"] = True
    elif phase == "hybrid":
        if not node_state.get("external_finished"):
            raise ValueError("external phase has not finished")
        node_state["hybrid_finished"] = True
    elif phase != "local":
        raise ValueError("unknown translation phase")


def can_retry_failed(entry, phase, now=None):
    if not isinstance(entry, dict) or entry.get('status') != 'failed':
        return False
    job = entry.get('job')
    if not isinstance(job, dict):
        return False
    old = job.get('model_phase')
    if (old, phase) in (('external', 'hybrid'), ('hybrid', 'local')):
        return True
    failed_at = entry.get('failed_at')
    # Capacity rejection occurs before worker execution; retry after cooldown.
    retryable_capacity = entry.get('failure_reason') == 'worker_capacity'
    return (old == phase and (phase == 'local' or retryable_capacity)
            and isinstance(failed_at, (int, float)) and not isinstance(failed_at, bool)
            and (time.time() if now is None else now) - failed_at >= 300)


def run_gateway_cycle(state, nodes, local_nodes, run_pass, save, *,
                      clock=time.time, sleep=time.sleep, duration=6 * 60 * 60,
                      pending_collection='auftraege', priority=None):
    """Run resumable per-node passes, then local passes within the cycle.

    A pass callback returns counters plus optional ``node_nicht_verfuegbar``
    and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
    identities remain owned by the manager/transport, not this scheduler.
    """
    if duration <= 0:
        raise ValueError('cycle duration must be positive')
    now = clock()
    cycle = state.get('modellzyklus')
    if not isinstance(cycle, dict) or now >= cycle.get('ende', 0):
        cycle = {'start': now, 'ende': now + duration,
                 'nodes': list(dict.fromkeys(nodes)), 'status': {}}
        if priority is not None:
            cycle['prioritaet'] = priority
        state['modellzyklus'] = cycle
        save(state)
    totals = {'erzeugt': 0, 'uebersprungen': 0, 'verworfen': 0, 'dateien': 0}
    unassigned = 0
    def add(result):
        nonlocal unassigned
        for key in totals:
            totals[key] += result.get(key, 0)
        unassigned += result.get('nicht_zugeordnet', 0)
    def finish():
        unresolved = 0
        for entry in state.get(pending_collection, {}).values():
            if not isinstance(entry, dict) or not isinstance(entry.get('job'), dict):
                continue
            job = entry['job']
            if job.get('model_cycle') != cycle['start']:
                continue
            if entry.get('status') != 'completed' or not entry.get('accepted'):
                unresolved += 1
        unfinished_nodes = sum(
            not all(cycle['status'].get(node, {}).get(phase + '_finished')
                    for phase in ('external', 'hybrid'))
            for node in cycle['nodes'])
        totals['verworfen'] = unassigned + unresolved + unfinished_nodes
        return totals

    while clock() < cycle['ende']:
        for phase in ('external', 'hybrid'):
            for node in cycle['nodes']:
                if clock() >= cycle['ende']:
                    return finish()
                node_state = cycle['status'].setdefault(node, {})
                if node_state.get(phase + '_finished'):
                    continue
                if phase == 'hybrid' and not node_state.get('external_finished'):
                    continue
                result = run_pass(node, phase, cycle['ende'])
                add(result)
                if result.get('zeitfenster_abgelaufen'):
                    return finish()
                if not result.get('node_nicht_verfuegbar') and result.get('gestartet', 1) > 0:
                    finish_phase(node_state, phase)
                    save(state)
        progress = 0
        failed = False
        for node in cycle['nodes']:
            if clock() >= cycle['ende']:
                break
            if node not in local_nodes or not cycle['status'].get(node, {}).get('hybrid_finished'):
                continue
            result = run_pass(node, 'local', cycle['ende'])
            add(result)
            progress += result.get('erzeugt', 0)
            failed |= bool(result.get('verworfen') or result.get('node_nicht_verfuegbar'))
            if result.get('zeitfenster_abgelaufen'):
                return finish()
        if not progress:
            pending = any(isinstance(entry, dict) and entry.get('status') == 'failed'
                          and isinstance(entry.get('job'), dict)
                          and entry['job'].get('model_phase') in ('external', 'hybrid', 'local')
                          and isinstance(entry.get('failed_at'), (int, float))
                          and entry['failed_at'] >= cycle['start']
                          for entry in state.get(pending_collection, {}).values())
            # A missing node is retained as unfinished, but must not hold the
            # manager lock for hours when no runnable work remains.
            if not (failed or pending):
                break
            remaining = cycle['ende'] - clock()
            if remaining <= 0:
                break
            sleep(min(300, remaining))
    return finish()
