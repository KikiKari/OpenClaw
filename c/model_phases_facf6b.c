// abstraction-provenance: {"artifact_sha256": "af4c6423aae18306a99546fbd805cd9af992442456500416662d491e167e5bcc", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "c"}
// model_phases.py — portiert nach c
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <threads.h>

typedef enum {
    PHASE_EXTERNAL,
    PHASE_HYBRID,
    PHASE_LOCAL,
    PHASE_UNKNOWN
} TranslationPhase;

typedef struct {
    const char *const *items;
    size_t count;
    const char *single_item;
} ModelList;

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

static char *copy_string(const char *value)
{
    size_t length;
    char *copy;

    if (value == NULL)
        return NULL;

    length = strlen(value);
    copy = malloc(length + 1);
    if (copy != NULL)
        memcpy(copy, value, length + 1);
    return copy;
}

ModelList models_for_phase(TranslationPhase phase, const char *override)
{
    ModelList result = { NULL, 0, NULL };

    if (override != NULL && override[0] != '\0') {
        result.single_item = override;
        result.items = &result.single_item;
        result.count = 1;
        return result;
    }

    switch (phase) {
    case PHASE_EXTERNAL:
        result.items = external_models;
        result.count = sizeof external_models / sizeof external_models[0];
        break;
    case PHASE_HYBRID:
        result.items = hybrid_models;
        result.count = sizeof hybrid_models / sizeof hybrid_models[0];
        break;
    case PHASE_LOCAL:
        result.items = local_models;
        result.count = sizeof local_models / sizeof local_models[0];
        break;
    case PHASE_UNKNOWN:
        break;
    }

    return result;
}

typedef struct {
    bool external_finished;
    bool hybrid_finished;
} NodePhaseState;

typedef enum {
    PHASE_RESULT_OK,
    PHASE_RESULT_UNKNOWN_PHASE,
    PHASE_RESULT_EXTERNAL_NOT_FINISHED
} PhaseResult;

bool next_phase(const NodePhaseState *node_state,
                double cycle_end,
                double now,
                TranslationPhase *next)
{
    if (next != NULL)
        *next = PHASE_UNKNOWN;
    if (now >= cycle_end)
        return false;

    if (node_state == NULL || !node_state->external_finished) {
        if (next != NULL)
            *next = PHASE_EXTERNAL;
    } else if (!node_state->hybrid_finished) {
        if (next != NULL)
            *next = PHASE_HYBRID;
    } else if (next != NULL) {
        *next = PHASE_LOCAL;
    }

    return true;
}

PhaseResult finish_phase(NodePhaseState *node_state, TranslationPhase phase)
{
    if (node_state == NULL)
        return PHASE_RESULT_UNKNOWN_PHASE;

    if (phase == PHASE_EXTERNAL) {
        node_state->external_finished = true;
    } else if (phase == PHASE_HYBRID) {
        if (!node_state->external_finished)
            return PHASE_RESULT_EXTERNAL_NOT_FINISHED;
        node_state->hybrid_finished = true;
    } else if (phase != PHASE_LOCAL) {
        return PHASE_RESULT_UNKNOWN_PHASE;
    }

    return PHASE_RESULT_OK;
}

typedef struct {
    bool is_dict;
    bool status_is_failed;
    bool job_is_dict;
    const char *model_phase;
    bool has_failed_at;
    double failed_at;
    bool failed_at_is_bool;
    const char *failure_reason;
} FailedEntry;

bool can_retry_failed(const FailedEntry *entry,
                      TranslationPhase phase,
                      bool has_now,
                      double now)
{
    const char *phase_name;
    bool retryable_capacity;
    bool phase_transition;

    if (phase == PHASE_EXTERNAL)
        phase_name = "external";
    else if (phase == PHASE_HYBRID)
        phase_name = "hybrid";
    else if (phase == PHASE_LOCAL)
        phase_name = "local";
    else
        phase_name = NULL;

    if (entry == NULL || !entry->is_dict || !entry->status_is_failed ||
        !entry->job_is_dict || entry->model_phase == NULL || phase_name == NULL)
        return false;

    phase_transition =
        (strcmp(entry->model_phase, "external") == 0 &&
         phase == PHASE_HYBRID) ||
        (strcmp(entry->model_phase, "hybrid") == 0 &&
         phase == PHASE_LOCAL);

    if (phase_transition)
        return true;

    retryable_capacity =
        entry->failure_reason != NULL &&
        strcmp(entry->failure_reason, "worker_capacity") == 0;

    if (strcmp(entry->model_phase, phase_name) != 0 ||
        (phase != PHASE_LOCAL && !retryable_capacity) ||
        !entry->has_failed_at || entry->failed_at_is_bool)
        return false;

    if (!has_now)
        now = (double)time(NULL);

    return now - entry->failed_at >= 300.0;
}

typedef struct {
    char *node;
    NodePhaseState state;
} CycleNode;

typedef struct {
    bool is_dict;
    bool job_is_dict;
    bool has_model_cycle;
    double model_cycle;
    bool status_is_completed;
    bool accepted;
    const char *collection;
} PendingEntry;

typedef struct {
    bool initialized;
    double start;
    double end;
    CycleNode *nodes;
    size_t node_count;
    bool has_priority;
    char *priority;
    PendingEntry *pending;
    size_t pending_count;
} GatewayState;

typedef struct {
    int64_t erzeugt;
    int64_t uebersprungen;
    int64_t verworfen;
    int64_t dateien;
    int64_t nicht_zugeordnet;
    int64_t gestartet;
    bool node_nicht_verfuegbar;
    bool zeitfenster_abgelaufen;
} PassResult;

typedef PassResult (*RunPassCallback)(void *context,
                                      const char *node,
                                      TranslationPhase phase,
                                      double cycle_end);
typedef void (*SaveCallback)(void *context, GatewayState *state);
typedef double (*ClockCallback)(void *context);
typedef void (*SleepCallback)(void *context, double seconds);

typedef struct {
    int64_t erzeugt;
    int64_t uebersprungen;
    int64_t verworfen;
    int64_t dateien;
} GatewayTotals;

typedef enum {
    GATEWAY_OK,
    GATEWAY_INVALID_DURATION,
    GATEWAY_INVALID_ARGUMENT,
    GATEWAY_OUT_OF_MEMORY
} GatewayResult;

static double default_clock(void *context)
{
    struct timespec now;
    (void)context;
    timespec_get(&now, TIME_UTC);
    return (double)now.tv_sec + (double)now.tv_nsec / 1000000000.0;
}

static void default_sleep(void *context, double seconds)
{
    struct timespec delay;
    (void)context;

    if (seconds <= 0.0)
        return;

    delay.tv_sec = (time_t)seconds;
    delay.tv_nsec = (long)((seconds - (double)delay.tv_sec) * 1000000000.0);
    if (delay.tv_nsec < 0)
        delay.tv_nsec = 0;
    thrd_sleep(&delay, NULL);
}

static bool string_in_list(const char *value,
                           const char *const *items,
                           size_t count)
{
    size_t i;

    for (i = 0; i < count; ++i) {
        if (items[i] != NULL && value != NULL &&
            strcmp(value, items[i]) == 0)
            return true;
    }
    return false;
}

static void free_cycle_nodes(CycleNode *nodes, size_t count)
{
    size_t i;

    for (i = 0; i < count; ++i)
        free(nodes[i].node);
    free(nodes);
}

static bool create_cycle(GatewayState *state,
                         const char *const *nodes,
                         size_t node_count,
                         double now,
                         double duration,
                         const char *priority)
{
    CycleNode *new_nodes = NULL;
    size_t unique_count = 0;
    size_t i, j;

    if (node_count != 0) {
        new_nodes = calloc(node_count, sizeof *new_nodes);
        if (new_nodes == NULL)
            return false;
    }

    for (i = 0; i < node_count; ++i) {
        bool duplicate = false;

        for (j = 0; j < unique_count; ++j) {
            if (strcmp(new_nodes[j].node, nodes[i]) == 0) {
                duplicate = true;
                break;
            }
        }
        if (duplicate)
            continue;

        new_nodes[unique_count].node = copy_string(nodes[i]);
        if (new_nodes[unique_count].node == NULL) {
            free_cycle_nodes(new_nodes, unique_count);
            return false;
        }
        ++unique_count;
    }

    char *priority_copy = NULL;
    if (priority != NULL) {
        priority_copy = copy_string(priority);
        if (priority_copy == NULL) {
            free_cycle_nodes(new_nodes, unique_count);
            return false;
        }
    }

    free_cycle_nodes(state->nodes, state->node_count);
    free(state->priority);

    state->nodes = new_nodes;
    state->node_count = unique_count;
    state->start = now;
    state->end = now + duration;
    state->initialized = true;
    state->has_priority = priority != NULL;
    state->priority = priority_copy;

    return true;
}

static NodePhaseState *find_node_state(GatewayState *state, const char *node)
{
    size_t i;

    for (i = 0; i < state->node_count; ++i) {
        if (strcmp(state->nodes[i].node, node) == 0)
            return &state->nodes[i].state;
    }
    return NULL;
}

static void add_result(GatewayTotals *totals,
                       int64_t *unassigned,
                       const PassResult *result)
{
    totals->erzeugt += result->erzeugt;
    totals->uebersprungen += result->uebersprungen;
    totals->verworfen += result->verworfen;
    totals->dateien += result->dateien;
    *unassigned += result->nicht_zugeordnet;
}

static GatewayTotals finish_cycle(const GatewayState *state,
                                  const char *pending_collection,
                                  GatewayTotals totals,
                                  int64_t unassigned)
{
    int64_t unresolved = 0;
    int64_t unfinished_nodes = 0;
    size_t i;

    for (i = 0; i < state->pending_count; ++i) {
        const PendingEntry *entry = &state->pending[i];

        if (pending_collection != NULL &&
            (entry->collection == NULL ||
             strcmp(entry->collection, pending_collection) != 0))
            continue;
        if (!entry->is_dict || !entry->job_is_dict ||
            !entry->has_model_cycle ||
            entry->model_cycle != state->start)
            continue;
        if (!entry->status_is_completed || !entry->accepted)
            ++unresolved;
    }

    for (i = 0; i < state->node_count; ++i) {
        if (!state->nodes[i].state.external_finished ||
            !state->nodes[i].state.hybrid_finished)
            ++unfinished_nodes;
    }

    totals.verworfen = unassigned + unresolved + unfinished_nodes;
    return totals;
}

GatewayResult run_gateway_cycle(
    GatewayState *state,
    const char *const *nodes,
    size_t node_count,
    const char *const *local_nodes,
    size_t local_node_count,
    RunPassCallback run_pass,
    SaveCallback save,
    void *callback_context,
    ClockCallback clock_callback,
    SleepCallback sleep_callback,
    double duration,
    const char *pending_collection,
    const char *priority,
    const char *const *repeat_external,
    size_t repeat_external_count,
    GatewayTotals *out_totals)
{
    GatewayTotals totals = { 0, 0, 0, 0 };
    int64_t unassigned = 0;
    unsigned idle_rounds = 0;
    double now;
    size_t i;

    if (out_totals != NULL)
        *out_totals = totals;
    if (duration <= 0.0)
        return GATEWAY_INVALID_DURATION;
    if (state == NULL || run_pass == NULL || save == NULL ||
        (node_count != 0 && nodes == NULL) ||
        (local_node_count != 0 && local_nodes == NULL) ||
        (repeat_external_count != 0 && repeat_external == NULL))
        return GATEWAY_INVALID_ARGUMENT;

    if (clock_callback == NULL)
        clock_callback = default_clock;
    if (sleep_callback == NULL)
        sleep_callback = default_sleep;
    if (pending_collection == NULL)
        pending_collection = "auftraege";

    now = clock_callback(callback_context);
    if (!state->initialized || now >= state->end) {
        if (!create_cycle(state, nodes, node_count, now, duration, priority))
            return GATEWAY_OUT_OF_MEMORY;
        save(callback_context, state);
    }

    while (clock_callback(callback_context) < state->end) {
        int64_t started = 0;
        TranslationPhase phase;
        const TranslationPhase first_phases[] = {
            PHASE_EXTERNAL, PHASE_HYBRID
        };
        size_t phase_index;

        for (phase_index = 0; phase_index < 2; ++phase_index) {
            phase = first_phases[phase_index];

            for (i = 0; i < state->node_count; ++i) {
                NodePhaseState *node_state;
                PassResult result;

                if (clock_callback(callback_context) >= state->end) {
                    totals = finish_cycle(state, pending_collection,
                                          totals, unassigned);
                    if (out_totals != NULL)
                        *out_totals = totals;
                    return GATEWAY_OK;
                }

                node_state = &state->nodes[i].state;
                if ((phase == PHASE_EXTERNAL &&
                     node_state->external_finished) ||
                    (phase == PHASE_HYBRID &&
                     node_state->hybrid_finished))
                    continue;
                if (phase == PHASE_HYBRID &&
                    !node_state->external_finished)
                    continue;

                result = run_pass(callback_context, state->nodes[i].node,
                                  phase, state->end);
                started += result.gestartet;
                add_result(&totals, &unassigned, &result);

                if (result.zeitfenster_abgelaufen) {
                    totals = finish_cycle(state, pending_collection,
                                          totals, unassigned);
                    if (out_totals != NULL)
                        *out_totals = totals;
                    return GATEWAY_OK;
                }
                if (!result.node_nicht_verfuegbar) {
                    PhaseResult finished = finish_phase(node_state, phase);
                    if (finished != PHASE_RESULT_OK)
                        return GATEWAY_INVALID_ARGUMENT;
                    save(callback_context, state);
                }
            }
        }

        int64_t progress = 0;
        for (i = 0; i < state->node_count; ++i) {
            const char *node = state->nodes[i].node;
            bool is_local;
            bool is_repeat;
            NodePhaseState *node_state;
            TranslationPhase local_phase;
            PassResult result;

            if (clock_callback(callback_context) >= state->end)
                break;

            is_local = string_in_list(node, local_nodes, local_node_count);
            is_repeat = string_in_list(node, repeat_external,
                                       repeat_external_count);
            node_state = find_node_state(state, node);

            if ((!is_local && !is_repeat) ||
                node_state == NULL ||
                !node_state->hybrid_finished)
                continue;

            local_phase = is_local ? PHASE_LOCAL : PHASE_EXTERNAL;
            result = run_pass(callback_context, node, local_phase, state->end);
            started += result.gestartet;
            add_result(&totals, &unassigned, &result);
            progress += result.erzeugt;

            if (result.zeitfenster_abgelaufen) {
                totals = finish_cycle(state, pending_collection,
                                      totals, unassigned);
                if (out_totals != NULL)
                    *out_totals = totals;
                return GATEWAY_OK;
            }
        }

        if (progress != 0) {
            idle_rounds = 0;
        } else {
            idle_rounds = started == 0 ? idle_rounds + 1 : 0;
            if (idle_rounds >= 2)
                break;

            if (started == 0) {
                double remaining = state->end - clock_callback(callback_context);
                double delay = remaining < 15.0 ? remaining : 15.0;
                if (delay < 0.0)
                    delay = 0.0;
                sleep_callback(callback_context, delay);
                continue;
            }

            double remaining = state->end - clock_callback(callback_context);
            if (remaining <= 0.0)
                break;
            sleep_callback(callback_context,
                           remaining < 30.0 ? remaining : 30.0);
        }
    }

    totals = finish_cycle(state, pending_collection, totals, unassigned);
    if (out_totals != NULL)
        *out_totals = totals;
    return GATEWAY_OK;
}
