// abstraction-provenance: {"artifact_sha256": "4910ba1f2e7de7424b631172f7afc02ab59400552073e0a8459f8572784037c8", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "c"}
// model_phases.py — portiert nach c
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#define _POSIX_C_SOURCE 199309L

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <errno.h>

typedef struct {
    bool external_finished;
    bool hybrid_finished;
} ModelPhaseNodeState;

typedef struct {
    char *node;
    ModelPhaseNodeState state;
} ModelPhaseNode;

typedef struct {
    bool valid;
    double start;
    double end;
    ModelPhaseNode *nodes;
    size_t node_count;
    char *priority;
    bool has_priority;
} ModelPhaseCycle;

typedef enum {
    MODEL_PHASE_NUMBER_NONE = 0,
    MODEL_PHASE_NUMBER_INTEGER,
    MODEL_PHASE_NUMBER_FLOAT,
    MODEL_PHASE_NUMBER_BOOLEAN
} ModelPhaseNumberKind;

typedef struct {
    const char *collection;
    const char *status;
    bool is_dictionary;
    bool job_is_dictionary;
    const char *model_phase;
    double model_cycle;
    bool has_model_cycle;
    bool accepted;
    const char *failure_reason;
    ModelPhaseNumberKind failed_at_kind;
    double failed_at;
} ModelPhasePendingEntry;

typedef struct {
    ModelPhaseCycle cycle;
    const ModelPhasePendingEntry *pending_entries;
    size_t pending_entry_count;
} ModelPhasesState;

typedef struct {
    int64_t erzeugt;
    int64_t uebersprungen;
    int64_t verworfen;
    int64_t dateien;
    int64_t nicht_zugeordnet;
    bool node_nicht_verfuegbar;
    bool zeitfenster_abgelaufen;
    bool has_gestartet;
    int64_t gestartet;
} ModelPhasePassResult;

typedef struct {
    int64_t erzeugt;
    int64_t uebersprungen;
    int64_t verworfen;
    int64_t dateien;
} ModelPhaseTotals;

typedef double (*ModelPhaseClock)(void *context);
typedef void (*ModelPhaseSleep)(double seconds, void *context);
typedef ModelPhasePassResult (*ModelPhaseRunPass)(
    const char *node,
    const char *phase,
    double cycle_end,
    void *context
);
typedef void (*ModelPhaseSave)(ModelPhasesState *state, void *context);

enum {
    MODEL_PHASE_OK = 0,
    MODEL_PHASE_INVALID_ARGUMENT = -1,
    MODEL_PHASE_OUT_OF_MEMORY = -2
};

static const char *const external_models[] = {
    "openrouter/deepseek/deepseek-v4.1-flash-1017",
    "openrouter/z-ai/glm-5.3",
    "openrouter/qwen/qwen3-coder-next",
    "openai/gpt-6-luna"
};

static const char *const hybrid_models[] = {
    "ollama/gemma4:12b",
    "ollama/qwen3.5:9b",
    "openai/gpt-6-luna",
    "openrouter/auto-code"
};

static const char *const local_models[] = {
    "ollama/mimo-v2.6:9b",
    "ollama/qwen3.5:9b",
    "ollama/gemma4:12b",
    "ollama/qwen3.5:4b",
    "ollama/gemma4:e4b"
};

static char *model_phases_strdup(const char *value)
{
    size_t length;
    char *copy;

    if (value == NULL) {
        return NULL;
    }

    length = strlen(value) + 1;
    copy = (char *)malloc(length);
    if (copy != NULL) {
        memcpy(copy, value, length);
    }
    return copy;
}

static bool model_phases_string_equal(const char *left, const char *right)
{
    if (left == NULL || right == NULL) {
        return left == right;
    }
    return strcmp(left, right) == 0;
}

/*
 * Returns the number of models, or -1 for an unknown phase.
 * If override is nonempty, it is the sole returned model.
 */
int models_for_phase(
    const char *phase,
    const char *override,
    const char **output,
    size_t output_capacity
)
{
    const char *const *models = NULL;
    size_t count = 0;
    size_t i;

    if (phase == NULL) {
        return -1;
    }

    if (strcmp(phase, "external") == 0) {
        models = external_models;
        count = sizeof(external_models) / sizeof(external_models[0]);
    } else if (strcmp(phase, "hybrid") == 0) {
        models = hybrid_models;
        count = sizeof(hybrid_models) / sizeof(hybrid_models[0]);
    } else if (strcmp(phase, "local") == 0) {
        models = local_models;
        count = sizeof(local_models) / sizeof(local_models[0]);
    } else {
        return -1;
    }

    if (override != NULL && override[0] != '\0') {
        if (output != NULL && output_capacity > 0) {
            output[0] = override;
        }
        return 1;
    }

    if (output != NULL) {
        size_t copied = count < output_capacity ? count : output_capacity;
        for (i = 0; i < copied; ++i) {
            output[i] = models[i];
        }
    }
    return (int)count;
}

/* Returns "external", "hybrid", "local", or NULL when the cycle has ended. */
const char *next_phase(
    const ModelPhaseNodeState *node_state,
    double cycle_end,
    double now
)
{
    static const ModelPhaseNodeState empty_state = { false, false };

    if (now >= cycle_end) {
        return NULL;
    }
    if (node_state == NULL) {
        node_state = &empty_state;
    }
    if (!node_state->external_finished) {
        return "external";
    }
    if (!node_state->hybrid_finished) {
        return "hybrid";
    }
    return "local";
}

/* Marks an external or hybrid pass complete, including terminal failure. */
int finish_phase(ModelPhaseNodeState *node_state, const char *phase)
{
    if (node_state == NULL || phase == NULL) {
        return MODEL_PHASE_INVALID_ARGUMENT;
    }

    if (strcmp(phase, "external") == 0) {
        node_state->external_finished = true;
    } else if (strcmp(phase, "hybrid") == 0) {
        if (!node_state->external_finished) {
            return MODEL_PHASE_INVALID_ARGUMENT;
        }
        node_state->hybrid_finished = true;
    } else if (strcmp(phase, "local") != 0) {
        return MODEL_PHASE_INVALID_ARGUMENT;
    }

    return MODEL_PHASE_OK;
}

bool can_retry_failed(
    const ModelPhasePendingEntry *entry,
    const char *phase,
    bool has_now,
    double now
)
{
    const char *old_phase;
    bool retryable_capacity;
    double timestamp;

    if (entry == NULL || phase == NULL ||
        !entry->is_dictionary ||
        !model_phases_string_equal(entry->status, "failed") ||
        !entry->job_is_dictionary) {
        return false;
    }

    old_phase = entry->model_phase;

    if ((model_phases_string_equal(old_phase, "external") &&
         strcmp(phase, "hybrid") == 0) ||
        (model_phases_string_equal(old_phase, "hybrid") &&
         strcmp(phase, "local") == 0)) {
        return true;
    }

    retryable_capacity =
        model_phases_string_equal(entry->failure_reason, "worker_capacity");

    if (!model_phases_string_equal(old_phase, phase) ||
        (strcmp(phase, "local") != 0 && !retryable_capacity) ||
        (entry->failed_at_kind != MODEL_PHASE_NUMBER_INTEGER &&
         entry->failed_at_kind != MODEL_PHASE_NUMBER_FLOAT)) {
        return false;
    }

    timestamp = entry->failed_at;
    if (!has_now) {
        now = (double)time(NULL);
    }
    return now - timestamp >= 300.0;
}

static double model_phases_default_clock(void *context)
{
    (void)context;
    return (double)time(NULL);
}

static void model_phases_default_sleep(double seconds, void *context)
{
    struct timespec requested;
    struct timespec remaining;

    (void)context;
    if (seconds <= 0.0) {
        return;
    }

    requested.tv_sec = (time_t)seconds;
    requested.tv_nsec = (long)((seconds - (double)requested.tv_sec) * 1000000000.0);
    if (requested.tv_nsec < 0) {
        requested.tv_nsec = 0;
    } else if (requested.tv_nsec >= 1000000000L) {
        requested.tv_sec += 1;
        requested.tv_nsec -= 1000000000L;
    }

    while (nanosleep(&requested, &remaining) == -1 && errno == EINTR) {
        requested = remaining;
    }
}

static void model_phases_free_cycle(ModelPhaseCycle *cycle)
{
    size_t i;

    if (cycle == NULL) {
        return;
    }
    for (i = 0; i < cycle->node_count; ++i) {
        free(cycle->nodes[i].node);
    }
    free(cycle->nodes);
    free(cycle->priority);
    memset(cycle, 0, sizeof(*cycle));
}

void model_phases_state_destroy(ModelPhasesState *state)
{
    if (state != NULL) {
        model_phases_free_cycle(&state->cycle);
    }
}

static bool model_phases_contains(
    const char *value,
    const char *const *values,
    size_t value_count
)
{
    size_t i;

    for (i = 0; i < value_count; ++i) {
        if (model_phases_string_equal(value, values[i])) {
            return true;
        }
    }
    return false;
}

static int model_phases_create_cycle(
    ModelPhaseCycle *cycle,
    double now,
    double duration,
    const char *const *nodes,
    size_t node_count,
    const char *priority,
    bool has_priority
)
{
    size_t i;
    size_t unique_count = 0;
    ModelPhaseNode *created = NULL;
    char *priority_copy = NULL;

    if (node_count > 0) {
        created = (ModelPhaseNode *)calloc(node_count, sizeof(*created));
        if (created == NULL) {
            return MODEL_PHASE_OUT_OF_MEMORY;
        }
    }

    for (i = 0; i < node_count; ++i) {
        size_t j;
        bool duplicate = false;
        const char *node = nodes != NULL ? nodes[i] : NULL;

        for (j = 0; j < unique_count; ++j) {
            if (model_phases_string_equal(created[j].node, node)) {
                duplicate = true;
                break;
            }
        }
        if (duplicate) {
            continue;
        }

        created[unique_count].node = model_phases_strdup(node);
        if (node != NULL && created[unique_count].node == NULL) {
            size_t k;
            for (k = 0; k < unique_count; ++k) {
                free(created[k].node);
            }
            free(created);
            return MODEL_PHASE_OUT_OF_MEMORY;
        }
        ++unique_count;
    }

    if (has_priority) {
        priority_copy = model_phases_strdup(priority);
        if (priority != NULL && priority_copy == NULL) {
            for (i = 0; i < unique_count; ++i) {
                free(created[i].node);
            }
            free(created);
            return MODEL_PHASE_OUT_OF_MEMORY;
        }
    }

    model_phases_free_cycle(cycle);
    cycle->valid = true;
    cycle->start = now;
    cycle->end = now + duration;
    cycle->nodes = created;
    cycle->node_count = unique_count;
    cycle->priority = priority_copy;
    cycle->has_priority = has_priority;
    return MODEL_PHASE_OK;
}

static void model_phases_add_result(
    ModelPhaseTotals *totals,
    int64_t *unassigned,
    const ModelPhasePassResult *result
)
{
    totals->erzeugt += result->erzeugt;
    totals->uebersprungen += result->uebersprungen;
    totals->verworfen += result->verworfen;
    totals->dateien += result->dateien;
    *unassigned += result->nicht_zugeordnet;
}

static bool model_phases_pending_for_cycle(
    const ModelPhasesState *state,
    const char *pending_collection,
    double cycle_start
)
{
    size_t i;

    for (i = 0; i < state->pending_entry_count; ++i) {
        const ModelPhasePendingEntry *entry = &state->pending_entries[i];

        if (!model_phases_string_equal(entry->collection, pending_collection) ||
            !entry->is_dictionary ||
            !model_phases_string_equal(entry->status, "failed") ||
            !entry->job_is_dictionary ||
            (entry->failed_at_kind != MODEL_PHASE_NUMBER_INTEGER &&
             entry->failed_at_kind != MODEL_PHASE_NUMBER_FLOAT) ||
            entry->failed_at < cycle_start) {
            continue;
        }

        if (model_phases_string_equal(entry->model_phase, "external") ||
            model_phases_string_equal(entry->model_phase, "hybrid") ||
            model_phases_string_equal(entry->model_phase, "local")) {
            return true;
        }
    }
    return false;
}

static int model_phases_finish_cycle(
    const ModelPhasesState *state,
    const char *pending_collection,
    ModelPhaseTotals *totals,
    int64_t unassigned
)
{
    size_t i;
    int64_t unresolved = 0;
    int64_t unfinished_nodes = 0;
    const ModelPhaseCycle *cycle = &state->cycle;

    for (i = 0; i < state->pending_entry_count; ++i) {
        const ModelPhasePendingEntry *entry = &state->pending_entries[i];

        if (!model_phases_string_equal(entry->collection, pending_collection) ||
            !entry->is_dictionary ||
            !entry->job_is_dictionary ||
            !entry->has_model_cycle ||
            entry->model_cycle != cycle->start) {
            continue;
        }

        if (!model_phases_string_equal(entry->status, "completed") ||
            !entry->accepted) {
            ++unresolved;
        }
    }

    for (i = 0; i < cycle->node_count; ++i) {
        const ModelPhaseNodeState *node_state = &cycle->nodes[i].state;
        if (!node_state->external_finished || !node_state->hybrid_finished) {
            ++unfinished_nodes;
        }
    }

    totals->verworfen = unassigned + unresolved + unfinished_nodes;
    return MODEL_PHASE_OK;
}

/*
 * Runs resumable per-node passes, then local passes within the cycle.
 *
 * The state and its cycle are updated in place. The caller owns pending_entries
 * and must keep them valid for the duration of this call.
 */
int run_gateway_cycle(
    ModelPhasesState *state,
    const char *const *nodes,
    size_t node_count,
    const char *const *local_nodes,
    size_t local_node_count,
    ModelPhaseRunPass run_pass,
    ModelPhaseSave save,
    ModelPhaseClock clock_callback,
    ModelPhaseSleep sleep_callback,
    double duration,
    const char *pending_collection,
    const char *priority,
    bool has_priority,
    const char *const *repeat_external,
    size_t repeat_external_count,
    void *context,
    ModelPhaseTotals *output_totals
)
{
    ModelPhaseTotals totals = { 0, 0, 0, 0 };
    int64_t unassigned = 0;
    double now;
    size_t i;

    if (output_totals != NULL) {
        *output_totals = totals;
    }
    if (state == NULL || run_pass == NULL || save == NULL || duration <= 0.0) {
        return MODEL_PHASE_INVALID_ARGUMENT;
    }

    if (clock_callback == NULL) {
        clock_callback = model_phases_default_clock;
    }
    if (sleep_callback == NULL) {
        sleep_callback = model_phases_default_sleep;
    }
    if (pending_collection == NULL) {
        pending_collection = "auftraege";
    }

    now = clock_callback(context);
    if (!state->cycle.valid || now >= state->cycle.end) {
        int status = model_phases_create_cycle(
            &state->cycle,
            now,
            duration,
            nodes,
            node_count,
            priority,
            has_priority
        );
        if (status != MODEL_PHASE_OK) {
            return status;
        }
        save(state, context);
    }

    while (clock_callback(context) < state->cycle.end) {
        static const char *const phases[] = { "external", "hybrid" };
        size_t phase_index;

        for (phase_index = 0; phase_index < 2; ++phase_index) {
            const char *phase = phases[phase_index];

            for (i = 0; i < state->cycle.node_count; ++i) {
                ModelPhaseNode *node = &state->cycle.nodes[i];
                ModelPhasePassResult result;
                bool finished;

                if (clock_callback(context) >= state->cycle.end) {
                    model_phases_finish_cycle(
                        state, pending_collection, &totals, unassigned
                    );
                    if (output_totals != NULL) {
                        *output_totals = totals;
                    }
                    return MODEL_PHASE_OK;
                }

                finished = strcmp(phase, "external") == 0
                    ? node->state.external_finished
                    : node->state.hybrid_finished;
                if (finished) {
                    continue;
                }
                if (strcmp(phase, "hybrid") == 0 &&
                    !node->state.external_finished) {
                    continue;
                }

                result = run_pass(node->node, phase, state->cycle.end, context);
                model_phases_add_result(&totals, &unassigned, &result);

                if (result.zeitfenster_abgelaufen) {
                    model_phases_finish_cycle(
                        state, pending_collection, &totals, unassigned
                    );
                    if (output_totals != NULL) {
                        *output_totals = totals;
                    }
                    return MODEL_PHASE_OK;
                }

                if (!result.node_nicht_verfuegbar &&
                    (!result.has_gestartet || result.gestartet > 0)) {
                    finish_phase(&node->state, phase);
                    save(state, context);
                }
            }
        }

        {
            int64_t progress = 0;
            bool failed = false;

            for (i = 0; i < state->cycle.node_count; ++i) {
                ModelPhaseNode *node = &state->cycle.nodes[i];
                bool is_local;
                bool is_repeat;
                const char *phase;
                ModelPhasePassResult result;

                if (clock_callback(context) >= state->cycle.end) {
                    break;
                }

                is_local = model_phases_contains(
                    node->node, local_nodes, local_node_count
                );
                is_repeat = model_phases_contains(
                    node->node, repeat_external, repeat_external_count
                );

                if ((!is_local && !is_repeat) ||
                    !node->state.hybrid_finished) {
                    continue;
                }

                phase = is_local ? "local" : "external";
                result = run_pass(node->node, phase, state->cycle.end, context);
                model_phases_add_result(&totals, &unassigned, &result);
                progress += result.erzeugt;
                failed = failed || result.verworfen != 0 ||
                         result.node_nicht_verfuegbar;

                if (result.zeitfenster_abgelaufen) {
                    model_phases_finish_cycle(
                        state, pending_collection, &totals, unassigned
                    );
                    if (output_totals != NULL) {
                        *output_totals = totals;
                    }
                    return MODEL_PHASE_OK;
                }
            }

            if (progress == 0) {
                bool pending = model_phases_pending_for_cycle(
                    state, pending_collection, state->cycle.start
                );

                /*
                 * A missing node remains unfinished, but must not hold the
                 * manager lock for hours when no runnable work remains.
                 */
                if (!failed && !pending) {
                    break;
                }

                {
                    double remaining = state->cycle.end - clock_callback(context);
                    if (remaining <= 0.0) {
                        break;
                    }
                    sleep_callback(remaining < 300.0 ? remaining : 300.0, context);
                }
            }
        }
    }

    model_phases_finish_cycle(state, pending_collection, &totals, unassigned);
    if (output_totals != NULL) {
        *output_totals = totals;
    }
    return MODEL_PHASE_OK;
}
