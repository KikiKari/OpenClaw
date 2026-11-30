#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "8f9663bdd05e93ddd1f06e6d01de3be72a892491afb3c422d3b344245a01d8bf", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "javascript"}
// model_phases.py — portiert nach javascript
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

/** Configured translation model chains for each execution phase. */

const PHASE_MODELS = {
    "external": [
        "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
        "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
        "openai/gpt-5.6-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
        "openrouter/auto",
    ],
    "hybrid": [
        "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/nemotron-3-nano:4b", "openrouter/auto",
    ],
    "local": [
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
        "ollama/llama3.2:3b",
    ],
};

function modelsForPhase(phase, override = null) {
    if (!PHASE_MODELS.hasOwnProperty(phase)) {
        throw new Error("unknown translation phase");
    }
    return override ? [override] : [...PHASE_MODELS[phase]];
}

function nextPhase(nodeState, cycleEnd, now) {
    /** Return the next eligible phase for a node within a single cycle.

    The caller persists nodeState and only records a phase after its pass has
    finished. Unknown in-flight attempts are reconciled by the transport, not
    by this scheduler.
    */
    if (now >= cycleEnd) {
        return null;
    }
    if (!nodeState.externalFinished) {
        return "external";
    }
    if (!nodeState.hybridFinished) {
        return "hybrid";
    }
    return "local";
}

function finishPhase(nodeState, phase) {
    /** Mark an external or hybrid pass complete, including terminal failure. */
    if (phase === "external") {
        nodeState.externalFinished = true;
    } else if (phase === "hybrid") {
        if (!nodeState.externalFinished) {
            throw new Error("external phase has not finished");
        }
        nodeState.hybridFinished = true;
    } else if (phase !== "local") {
        throw new Error("unknown translation phase");
    }
}

function canRetryFailed(entry, phase, now = null) {
    if (typeof entry !== 'object' || entry === null || entry.status !== 'failed') {
        return false;
    }
    const job = entry.job;
    if (typeof job !== 'object' || job === null) {
        return false;
    }
    const old = job.modelPhase;
    if ((old === 'external' && phase === 'hybrid') || (old === 'hybrid' && phase === 'local')) {
        return true;
    }
    const failedAt = entry.failedAt;
    // Capacity rejection occurs before worker execution; retry after cooldown.
    const retryableCapacity = entry.failureReason === 'worker_capacity';
    return (old === phase && (phase === 'local' || retryableCapacity)
            && typeof failedAt === 'number' && !Number.isNaN(failedAt)
            && (now === null ? Date.now() / 1000 : now) - failedAt >= 300);
}

async function runGatewayCycle(state, nodes, localNodes, runPass, save, {
    clock = () => Date.now() / 1000,
    sleep = (ms) => new Promise(resolve => setTimeout(resolve, ms)),
    duration = 6 * 60 * 60,
    pendingCollection = 'auftraege',
    priority = null
} = {}) {
    /** Run resumable per-node passes, then local passes within the cycle.

    A pass callback returns counters plus optional `nodeNichtVerfuegbar`
    and `zeitfensterAbgelaufen` flags. Completed translations and attempt
    identities remain owned by the manager/transport, not this scheduler.
    */
    if (duration <= 0) {
        throw new Error('cycle duration must be positive');
    }
    let now = clock();
    let cycle = state.modellzyklus;
    if (typeof cycle !== 'object' || cycle === null || now >= (cycle.ende || 0)) {
        cycle = { start: now, ende: now + duration, nodes: [...new Set(nodes)], status: {} };
        if (priority !== null) {
            cycle.prioritaet = priority;
        }
        state.modellzyklus = cycle;
        await save(state);
    }
    const totals = { erzeugt: 0, uebersprungen: 0, verworfen: 0, dateien: 0 };
    let unassigned = 0;
    
    function add(result) {
        for (const key in totals) {
            if (totals.hasOwnProperty(key)) {
                totals[key] += result[key] || 0;
            }
        }
        unassigned += result.nichtZugeordnet || 0;
    }
    
    function finish() {
        let unresolved = 0;
        const pendingEntries = state[pendingCollection] || {};
        for (const key in pendingEntries) {
            const entry = pendingEntries[key];
            if (typeof entry !== 'object' || entry === null || typeof entry.job !== 'object' || entry.job === null) {
                continue;
            }
            const job = entry.job;
            if (job.modelCycle !== cycle.start) {
                continue;
            }
            if (entry.status !== 'completed' || !entry.accepted) {
                unresolved++;
            }
        }
        let unfinishedNodes = 0;
        for (const node of cycle.nodes) {
            const nodeStatus = cycle.status[node] || {};
            if (!(nodeStatus.externalFinished && nodeStatus.hybridFinished)) {
                unfinishedNodes++;
            }
        }
        totals.verworfen = unassigned + unresolved + unfinishedNodes;
        return totals;
    }

    while (clock() < cycle.ende) {
        for (const phase of ['external', 'hybrid']) {
            for (const node of cycle.nodes) {
                if (clock() >= cycle.ende) {
                    return finish();
                }
                if (!cycle.status[node]) {
                    cycle.status[node] = {};
                }
                const nodeState = cycle.status[node];
                if (nodeState[phase + 'Finished']) {
                    continue;
                }
                if (phase === 'hybrid' && !nodeState.externalFinished) {
                    continue;
                }
                const result = await runPass(node, phase, cycle.ende);
                add(result);
                if (result.zeitfensterAbgelaufen) {
                    return finish();
                }
                if (!result.nodeNichtVerfuegbar && (result.gestartet || 1) > 0) {
                    finishPhase(nodeState, phase);
                    await save(state);
                }
            }
        }
        let progress = 0;
        let failed = false;
        for (const node of cycle.nodes) {
            if (clock() >= cycle.ende) {
                break;
            }
            if (!localNodes.includes(node) || !(cycle.status[node] || {}).hybridFinished) {
                continue;
            }
            const result = await runPass(node, 'local', cycle.ende);
            add(result);
            progress += result.erzeugt || 0;
            failed = failed || Boolean(result.verworfen || result.nodeNichtVerfuegbar);
            if (result.zeitfensterAbgelaufen) {
                return finish();
            }
        }
        if (!progress) {
            const pendingEntries = state[pendingCollection] || {};
            const pending = Object.values(pendingEntries).some(entry => 
                typeof entry === 'object' && entry !== null &&
                entry.status === 'failed' &&
                typeof entry.job === 'object' && entry.job !== null &&
                ['external', 'hybrid', 'local'].includes(entry.job.modelPhase) &&
                typeof entry.failedAt === 'number' &&
                entry.failedAt >= cycle.start
            );
            // A missing node is retained as unfinished, but must not hold the
            // manager lock for hours when no runnable work remains.
            if (!(failed || pending)) {
                break;
            }
            const remaining = cycle.ende - clock();
            if (remaining <= 0) {
                break;
            }
            await sleep(Math.min(300000, remaining * 1000));
        }
    }
    return finish();
}

module.exports = {
    modelsForPhase,
    nextPhase,
    finishPhase,
    canRetryFailed,
    runGatewayCycle
};
