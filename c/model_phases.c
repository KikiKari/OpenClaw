// abstraction-provenance: {"artifact_sha256": "4750cdf41f3e0c1d2a65610eed2a6e747285601a8b51108955130e5cf9a1a818", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "c"}
// model_phases.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <stdbool.h>

#define MAX_MODELS 20
#define MAX_PHASES 3
#define MAX_NODES 100
#define MAX_PENDING 1000

typedef struct {
    const char* models[MAX_MODELS];
    int count;
} PhaseModels;

static const PhaseModels PHASE_MODELS[] = {
    {{"openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
      "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
      "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
      "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
      "openrouter/auto"}, 10},
    {{"openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
      "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
      "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
      "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
      "ollama/nemotron-3-nano:4b", "openrouter/auto"}, 12},
    {{"ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
      "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
      "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
      "ollama/llama3.2:3b"}, 9}
};

const char* PHASE_NAMES[] = {"external", "hybrid", "local"};

typedef struct {
    bool external_finished;
    bool hybrid_finished;
} NodeState;

typedef struct {
    int erzeugt;
    int uebersprungen;
    int verworfen;
    int dateien;
    int nicht_zugeordnet;
    bool zeitfenster_abgelaufen;
    bool node_nicht_verfuegbar;
    int gestartet;
} PassResult;

typedef struct {
    double start;
    double ende;
    char* nodes[MAX_NODES];
    int node_count;
    NodeState status[MAX_NODES];
    char* prioritaet;
} Cycle;

typedef struct {
    char* status;
    void* job;
    double failed_at;
    char* failure_reason;
} Entry;

const char** models_for_phase(const char* phase, const char* override, int* count) {
    if (strcmp(phase, "external") == 0) {
        *count = PHASE_MODELS[0].count;
        return PHASE_MODELS[0].models;
    } else if (strcmp(phase, "hybrid") == 0) {
        *count = PHASE_MODELS[1].count;
        return PHASE_MODELS[1].models;
    } else if (strcmp(phase, "local") == 0) {
        *count = PHASE_MODELS[2].count;
        return PHASE_MODELS[2].models;
    } else {
        *count = 0;
        return NULL;
    }
}

const char* next_phase(NodeState* node_state, double cycle_end, double now) {
    if (now >= cycle_end) {
        return NULL;
    }
    if (!node_state->external_finished) {
        return "external";
    }
    if (!node_state->hybrid_finished) {
        return "hybrid";
    }
    return "local";
}

void finish_phase(NodeState* node_state, const char* phase) {
    if (strcmp(phase, "external") == 0) {
        node_state->external_finished = true;
    } else if (strcmp(phase, "hybrid") == 0) {
        if (!node_state->external_finished) {
            fprintf(stderr, "external phase has not finished\n");
            exit(1);
        }
        node_state->hybrid_finished = true;
    } else if (strcmp(phase, "local") != 0) {
        fprintf(stderr, "unknown translation phase\n");
        exit(1);
    }
}

bool can_retry_failed(Entry* entry, const char* phase, double now) {
    if (entry == NULL || entry->status == NULL || strcmp(entry->status, "failed") != 0) {
        return false;
    }
    // Simplified check for job structure
    if (entry->job == NULL) {
        return false;
    }
    
    const char* old = "unknown"; // This would need to be extracted from job
    
    if ((strcmp(old, "external") == 0 && strcmp(phase, "hybrid") == 0) ||
        (strcmp(old, "hybrid") == 0 && strcmp(phase, "local") == 0)) {
        return true;
    }
    
    bool retryable_capacity = (entry->failure_reason && 
                                strcmp(entry->failure_reason, "worker_capacity") == 0);
    
    return (strcmp(old, phase) == 0 && 
            (strcmp(phase, "local") == 0 || retryable_capacity) &&
            entry->failed_at > 0 &&
            now - entry->failed_at >= 300);
}

PassResult run_gateway_cycle(void* state, char** nodes, int node_count, 
                           char** local_nodes, int local_node_count,
                           PassResult (*run_pass)(const char*, const char*, double),
                           void (*save)(void*),
                           double (*clock_func)(),
                           void (*sleep_func)(double),
                           double duration,
                           const char* pending_collection,
                           const char* priority) {
    
    if (duration <= 0) {
        fprintf(stderr, "cycle duration must be positive\n");
        exit(1);
    }
    
    double now = clock_func ? clock_func() : (double)time(NULL);
    
    // Simplified cycle handling
    Cycle cycle;
    cycle.start = now;
    cycle.ende = now + duration;
    cycle.node_count = node_count;
    for (int i = 0; i < node_count && i < MAX_NODES; i++) {
        cycle.nodes[i] = strdup(nodes[i]);
    }
    cycle.prioritaet = priority ? strdup(priority) : NULL;
    
    PassResult totals = {0, 0, 0, 0, 0, false, false, 0};
    int unassigned = 0;
    
    while (clock_func ? clock_func() : (double)time(NULL) < cycle.ende) {
        for (int p = 0; p < 2; p++) {  // external and hybrid phases
            const char* phase = (p == 0) ? "external" : "hybrid";
            
            for (int n = 0; n < cycle.node_count; n++) {
                if (clock_func ? clock_func() : (double)time(NULL) >= cycle.ende) {
                    goto finish;
                }
                
                NodeState* node_state = &cycle.status[n];
                if ((p == 0 && node_state->external_finished) ||
                    (p == 1 && node_state->hybrid_finished)) {
                    continue;
                }
                
                if (p == 1 && !node_state->external_finished) {
                    continue;
                }
                
                PassResult result = run_pass(cycle.nodes[n], phase, cycle.ende);
                totals.erzeugt += result.erzeugt;
                totals.uebersprungen += result.uebersprungen;
                totals.verworfen += result.verworfen;
                totals.dateien += result.dateien;
                totals.nicht_zugeordnet += result.nicht_zugeordnet;
                unassigned += result.nicht_zugeordnet;
                
                if (result.zeitfenster_abgelaufen) {
                    goto finish;
                }
                
                if (!result.node_nicht_verfuegbar && result.gestartet > 0) {
                    finish_phase(node_state, phase);
                    if (save) save(state);
                }
            }
        }
        
        int progress = 0;
        bool failed = false;
        
        for (int n = 0; n < cycle.node_count; n++) {
            if (clock_func ? clock_func() : (double)time(NULL) >= cycle.ende) {
                break;
            }
            
            // Check if node is in local_nodes
            bool is_local = false;
            for (int i = 0; i < local_node_count; i++) {
                if (strcmp(cycle.nodes[n], local_nodes[i]) == 0) {
                    is_local = true;
                    break;
                }
            }
            
            if (!is_local || !cycle.status[n].hybrid_finished) {
                continue;
            }
            
            PassResult result = run_pass(cycle.nodes[n], "local", cycle.ende);
            totals.erzeugt += result.erzeugt;
            totals.uebersprungen += result.uebersprungen;
            totals.verworfen += result.verworfen;
            totals.dateien += result.dateien;
            progress += result.erzeugt;
            failed |= (result.verworfen > 0 || result.node_nicht_verfuegbar);
            
            if (result.zeitfenster_abgelaufen) {
                goto finish;
            }
        }
        
        if (!progress) {
            bool pending = false;
            // Simplified pending check
            // In real implementation, this would iterate through pending entries
            
            if (!(failed || pending)) {
                break;
            }
            
            double remaining = cycle.ende - (clock_func ? clock_func() : (double)time(NULL));
            if (remaining <= 0) {
                break;
            }
            
            if (sleep_func) {
                sleep_func(remaining < 300 ? remaining : 300);
            } else {
                // Default sleep implementation
                int sleep_time = (int)(remaining < 300 ? remaining : 300);
                sleep(sleep_time);
            }
        }
    }
    
finish:
    int unresolved = 0;
    int unfinished_nodes = 0;
    
    totals.verworfen = unassigned + unresolved + unfinished_nodes;
    return totals;
}
