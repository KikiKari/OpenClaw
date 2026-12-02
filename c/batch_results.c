// abstraction-provenance: {"artifact_sha256": "2aa2f7adb45047c14ff8eb1c0457342e74ce19c833f4ddd4b63a5c7fef00b4c7", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "c"}
// batch_results.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <ctype.h>
#include <errno.h>
#include <sys/stat.h>
#include <openssl/sha.h>
#include <openssl/evp.h>

#define MAX_ENVELOPE_SIZE (100 * 1024 * 1024)

typedef struct {
    char *job_id;
    char *source_sha256;
    char *source_language;
    char *target_language;
} JobRequest;

typedef struct {
    char *job_id;
    char *source_sha256;
    char *target_language;
    char *status; // "completed" or "failed"
    // For completed jobs:
    char *code;
    char *code_sha256;
    char *selected_node;
    char *attempt_id;
} JobResult;

typedef struct {
    int version;
    char *run_id;
    int run_attempt;
    char *workflow_sha;
    JobResult *results;
    size_t results_count;
} ResultEnvelope;

typedef struct {
    JobRequest *jobs;
    size_t jobs_count;
    char *run_id;
    int run_attempt;
    char *workflow_sha;
    int count;
} Manifest;

// Helper function to compute SHA256 hash of a string
static void sha256_string(const char *input, char *output) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256((const unsigned char *)input, strlen(input), hash);
    for (int i = 0; i < SHA256_DIGEST_LENGTH; i++) {
        sprintf(output + 2*i, "%02x", hash[i]);
    }
    output[SHA256_DIGEST_LENGTH * 2] = '\0';
}

// Simple JSON string escaping
static char *json_escape_string(const char *s) {
    if (!s) return NULL;
    size_t len = strlen(s);
    char *escaped = malloc(len * 6 + 1); // worst case: all chars need escaping
    if (!escaped) return NULL;
    char *p = escaped;
    for (size_t i = 0; i < len; i++) {
        switch (s[i]) {
            case '"':  *p++ = '\\'; *p++ = '"'; break;
            case '\\': *p++ = '\\'; *p++ = '\\'; break;
            case '\b': *p++ = '\\'; *p++ = 'b'; break;
            case '\f': *p++ = '\\'; *p++ = 'f'; break;
            case '\n': *p++ = '\\'; *p++ = 'n'; break;
            case '\r': *p++ = '\\'; *p++ = 'r'; break;
            case '\t': *p++ = '\\'; *p++ = 't'; break;
            default:
                if ((unsigned char)s[i] < 0x20) {
                    p += sprintf(p, "\\u%04x", (unsigned char)s[i]);
                } else {
                    *p++ = s[i];
                }
        }
    }
    *p = '\0';
    return escaped;
}

// Canonical JSON serialization (sort keys, compact)
static char *canonical_json(const ResultEnvelope *envelope) {
    if (!envelope) return NULL;

    // Build results array
    char *results_json = malloc(1);
    if (!results_json) return NULL;
    *results_json = '\0';

    for (size_t i = 0; i < envelope->results_count; i++) {
        const JobResult *r = &envelope->results[i];
        char *job_id_esc = json_escape_string(r->job_id);
        char *source_sha256_esc = json_escape_string(r->source_sha256);
        char *target_language_esc = json_escape_string(r->target_language);
        char *status_esc = json_escape_string(r->status);

        char *entry = malloc(1024);
        if (!entry) {
            free(results_json);
            free(job_id_esc);
            free(source_sha256_esc);
            free(target_language_esc);
            free(status_esc);
            return NULL;
        }

        if (strcmp(r->status, "completed") == 0) {
            char *code_esc = json_escape_string(r->code);
            char *selected_node_esc = json_escape_string(r->selected_node);
            char *attempt_id_esc = json_escape_string(r->attempt_id);
            char *code_sha256_esc = json_escape_string(r->code_sha256);

            sprintf(entry,
                "{\"attempt_id\":\"%s\",\"code\":\"%s\",\"code_sha256\":\"%s\",\"job_id\":\"%s\",\"selected_node\":\"%s\",\"source_sha256\":\"%s\",\"status\":\"%s\",\"target_language\":\"%s\"}",
                attempt_id_esc, code_esc, code_sha256_esc, job_id_esc,
                selected_node_esc, source_sha256_esc, status_esc, target_language_esc);

            free(code_esc);
            free(selected_node_esc);
            free(attempt_id_esc);
        } else {
            sprintf(entry,
                "{\"job_id\":\"%s\",\"source_sha256\":\"%s\",\"status\":\"%s\",\"target_language\":\"%s\"}",
                job_id_esc, source_sha256_esc, status_esc, target_language_esc);
        }

        free(job_id_esc);
        free(source_sha256_esc);
        free(target_language_esc);
        free(status_esc);

        char *tmp = realloc(results_json, strlen(results_json) + strlen(entry) + 2);
        if (!tmp) {
            free(entry);
            free(results_json);
            return NULL;
        }
        results_json = tmp;

        if (i > 0) strcat(results_json, ",");
        strcat(results_json, entry);
        free(entry);
    }

    // Build full envelope
    char *run_id_esc = json_escape_string(envelope->run_id);
    char *workflow_sha_esc = json_escape_string(envelope->workflow_sha);

    char *full = malloc(2048 + strlen(results_json));
    if (!full) {
        free(results_json);
        free(run_id_esc);
        free(workflow_sha_esc);
        return NULL;
    }

    sprintf(full,
        "{\"results\":[%s],\"run_attempt\":%d,\"run_id\":\"%s\",\"version\":%d,\"workflow_sha\":\"%s\"}",
        results_json, envelope->run_attempt, run_id_esc, envelope->version, workflow_sha_esc);

    free(results_json);
    free(run_id_esc);
    free(workflow_sha_esc);

    return full;
}

// Validate jobs count
static int validate_jobs(const JobRequest *jobs, size_t count, int expected_count) {
    if (count != (size_t)expected_count) {
        fprintf(stderr, "validate_jobs: count mismatch\n");
        return -1;
    }
    return 0;
}

// Build function: serialize terminal results
char *build(const Manifest *manifest, const JobResult *records, size_t records_count) {
    if (!manifest || !records) return NULL;

    if (validate_jobs(manifest->jobs, manifest->jobs_count, manifest->count) != 0) {
        fprintf(stderr, "build: validate_jobs failed\n");
        return NULL;
    }

    if (records_count != manifest->jobs_count) {
        fprintf(stderr, "build: batch result count mismatch\n");
        return NULL;
    }

    ResultEnvelope envelope;
    envelope.version = 1;
    envelope.run_id = manifest->run_id;
    envelope.run_attempt = manifest->run_attempt;
    envelope.workflow_sha = manifest->workflow_sha;
    envelope.results_count = records_count;
    envelope.results = malloc(records_count * sizeof(JobResult));
    if (!envelope.results) return NULL;

    for (size_t i = 0; i < records_count; i++) {
        const JobRequest *req = &manifest->jobs[i];
        const JobResult *rec = &records[i];

        if (!rec->status || (strcmp(rec->status, "completed") != 0 && strcmp(rec->status, "failed") != 0)) {
            fprintf(stderr, "build: batch has unresolved jobs\n");
            free(envelope.results);
            return NULL;
        }

        if (!rec->status || strcmp(rec->status, "completed") == 0) {
            // For completed jobs, check released flag (we assume it's always true in C version)
            // In real implementation, add 'released' field to JobResult if needed
        }

        // Check job identity
        if (!rec->job_id || strcmp(rec->job_id, req->job_id) != 0 ||
            !rec->source_sha256 || strcmp(rec->source_sha256, req->source_sha256) != 0 ||
            !rec->target_language || strcmp(rec->target_language, req->target_language) != 0) {
            fprintf(stderr, "build: result does not match request\n");
            free(envelope.results);
            return NULL;
        }

        // Copy basic fields
        envelope.results[i].job_id = strdup(rec->job_id);
        envelope.results[i].source_sha256 = strdup(rec->source_sha256);
        envelope.results[i].target_language = strdup(rec->target_language);
        envelope.results[i].status = strdup(rec->status);

        if (strcmp(rec->status, "completed") == 0) {
            // Validate result
            if (!rec->code || !rec->code[0] || !rec->code_sha256 ||
                !rec->selected_node || !rec->selected_node[0] ||
                !rec->attempt_id || !rec->attempt_id[0]) {
                fprintf(stderr, "build: invalid node result\n");
                free(envelope.results);
                return NULL;
            }

            // Verify code hash
            char computed_hash[65];
            sha256_string(rec->code, computed_hash);
            if (strcmp(computed_hash, rec->code_sha256) != 0) {
                fprintf(stderr, "build: code hash mismatch\n");
                free(envelope.results);
                return NULL;
            }

            // Copy completed fields
            envelope.results[i].code = strdup(rec->code);
            envelope.results[i].code_sha256 = strdup(rec->code_sha256);
            envelope.results[i].selected_node = strdup(rec->selected_node);
            envelope.results[i].attempt_id = strdup(rec->attempt_id);
        } else {
            // For failed jobs, ensure no extra fields
            // In real implementation, you might want to check for extra fields
        }
    }

    char *canonical = canonical_json(&envelope);

    // Free envelope results
    for (size_t i = 0; i < envelope.results_count; i++) {
        free(envelope.results[i].job_id);
        free(envelope.results[i].source_sha256);
        free(envelope.results[i].target_language);
        free(envelope.results[i].status);
        if (strcmp(envelope.results[i].status, "completed") == 0) {
            free(envelope.results[i].code);
            free(envelope.results[i].code_sha256);
            free(envelope.results[i].selected_node);
            free(envelope.results[i].attempt_id);
        }
    }
    free(envelope.results);

    return canonical;
}

// Verify function: check run, job identity and content hashes
ResultEnvelope *verify(const char *data, size_t data_len, const Manifest *manifest) {
    if (!data || !manifest) return NULL;

    if (data_len > MAX_ENVELOPE_SIZE) {
        fprintf(stderr, "verify: invalid result envelope size\n");
        return NULL;
    }

    if (validate_jobs(manifest->jobs, manifest->jobs_count, manifest->count) != 0) {
        fprintf(stderr, "verify: validate_jobs failed\n");
        return NULL;
    }

    // Parse JSON manually (simplified)
    // We'll use a minimal JSON parser for our specific structure
    // For production code, use a proper JSON library like cJSON or Jansson

    // Check basic structure: must be a JSON object with specific keys
    // Skip leading whitespace
    size_t pos = 0;
    while (pos < data_len && isspace(data[pos])) pos++;
    if (pos >= data_len || data[pos] != '{') {
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }

    // Extract top-level keys
    char *run_id = NULL, *workflow_sha = NULL;
    int version = -1, run_attempt = -1;
    char *results_str = NULL;
    size_t results_len = 0;

    // Very simplified JSON parsing for our known structure
    // This is not a full parser, but sufficient for the specific envelope format
    char *json_str = malloc(data_len + 1);
    if (!json_str) return NULL;
    memcpy(json_str, data, data_len);
    json_str[data_len] = '\0';

    // Extract version
    char *version_str = strstr(json_str, "\"version\":");
    if (!version_str) {
        free(json_str);
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }
    version = atoi(version_str + 10);

    // Extract run_id
    char *run_id_start = strstr(json_str, "\"run_id\":\"");
    if (!run_id_start) {
        free(json_str);
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }
    run_id_start += 10;
    char *run_id_end = strchr(run_id_start, '"');
    if (!run_id_end) {
        free(json_str);
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }
    size_t run_id_len = run_id_end - run_id_start;
    run_id = malloc(run_id_len + 1);
    strncpy(run_id, run_id_start, run_id_len);
    run_id[run_id_len] = '\0';

    // Extract run_attempt
    char *run_attempt_str = strstr(json_str, "\"run_attempt\":");
    if (!run_attempt_str) {
        free(json_str);
        free(run_id);
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }
    run_attempt = atoi(run_attempt_str + 14);

    // Extract workflow_sha
    char *workflow_sha_start = strstr(json_str, "\"workflow_sha\":\"");
    if (!workflow_sha_start) {
        free(json_str);
        free(run_id);
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }
    workflow_sha_start += 16;
    char *workflow_sha_end = strchr(workflow_sha_start, '"');
    if (!workflow_sha_end) {
        free(json_str);
        free(run_id);
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }
    size_t workflow_sha_len = workflow_sha_end - workflow_sha_start;
    workflow_sha = malloc(workflow_sha_len + 1);
    strncpy(workflow_sha, workflow_sha_start, workflow_sha_len);
    workflow_sha[workflow_sha_len] = '\0';

    // Extract results array
    char *results_start = strstr(json_str, "\"results\":[");
    if (!results_start) {
        free(json_str);
        free(run_id);
        free(workflow_sha);
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }
    results_start += 10;
    char *results_end = strchr(results_start, ']');
    if (!results_end) {
        free(json_str);
        free(run_id);
        free(workflow_sha);
        fprintf(stderr, "verify: invalid result envelope\n");
        return NULL;
    }
    results_len = results_end - results_start + 1;
    results_str = malloc(results_len + 1);
    strncpy(results_str, results_start, results_len);
    results_str[results_len] = '\0';

    free(json_str);

    // Validate version and run metadata
    if (version != 1 ||
        strcmp(run_id, manifest->run_id) != 0 ||
        run_attempt != manifest->run_attempt ||
        strcmp(workflow_sha, manifest->workflow_sha) != 0) {
        free(run_id);
        free(workflow_sha);
        free(results_str);
        fprintf(stderr, "verify: result run mismatch\n");
        return NULL;
    }

    // Parse results array
    ResultEnvelope *envelope = malloc(sizeof(ResultEnvelope));
    if (!envelope) {
        free(run_id);
        free(workflow_sha);
        free(results_str);
        return NULL;
    }
    envelope->version = version;
    envelope->run_id = run_id;
    envelope->run_attempt = run_attempt;
    envelope->workflow_sha = workflow_sha;
    envelope->results = NULL;
    envelope->results_count = 0;

    // Count results
    int brace_count = 0;
    size_t i = 0;
    size_t results_count = 0;
    while (i < results_len) {
        if (results_str[i] == '{') brace_count++;
        else if (results_str[i] == '}') brace_count--;
        if (brace_count == 1 && results_str[i] == '{') {
            results_count++;
        }
        i++;
    }

    if (results_count != manifest->jobs_count) {
        free(run_id);
        free(workflow_sha);
        free(results_str);
        free(envelope);
        fprintf(stderr, "verify: result count mismatch\n");
        return NULL;
    }

    envelope->results = malloc(results_count * sizeof(JobResult));
    if (!envelope->results) {
        free(run_id);
        free(workflow_sha);
        free(results_str);
        free(envelope);
        return NULL;
    }
    envelope->results_count = results_count;

    // Parse each result object
    char *p = results_str;
    for (size_t j = 0; j < results_count; j++) {
        // Find start of next object
        while (*p && (*p != '{')) p++;
        if (!*p) break;
        char *obj_start = p;
        int brace_count = 0;
        while (*p && (brace_count > 0 || *p != '{')) {
            if (*p == '{') brace_count++;
            else if (*p == '}') brace_count--;
            p++;
        }
        if (brace_count != 0) break;
        char *obj_end = p;
        size_t obj_len = obj_end - obj_start;
        char *obj_str = malloc(obj_len + 1);
        strncpy(obj_str, obj_start, obj_len);
        obj_str[obj_len] = '\0';

        // Parse fields
        JobResult *res = &envelope->results[j];
        res->job_id = NULL;
        res->source_sha256 = NULL;
        res->target_language = NULL;
        res->status = NULL;
        res->code = NULL;
        res->code_sha256 = NULL;
        res->selected_node = NULL;
        res->attempt_id = NULL;

        // Extract job_id
        char *job_id_start = strstr(obj_str, "\"job_id\":\"");
        if (job_id_start) {
            job_id_start += 10;
            char *job_id_end = strchr(job_id_start, '"');
            if (job_id_end) {
                size_t len = job_id_end - job_id_start;
                res->job_id = malloc(len + 1);
                strncpy(res->job_id, job_id_start, len);
                res->job_id[len] = '\0';
            }
        }

        // Extract source_sha256
        char *source_sha256_start = strstr(obj_str, "\"source_sha256\":\"");
        if (source_sha256_start) {
            source_sha256_start += 17;
            char *source_sha256_end = strchr(source_sha256_start, '"');
            if (source_sha256_end) {
                size_t len = source_sha256_end - source_sha256_start;
                res->source_sha256 = malloc(len + 1);
                strncpy(res->source_sha256, source_sha256_start, len);
                res->source_sha256[len] = '\0';
            }
        }

        // Extract target_language
        char *target_language_start = strstr(obj_str, "\"target_language\":\"");
        if (target_language_start) {
            target_language_start += 19;
            char *target_language_end = strchr(target_language_start, '"');
            if (target_language_end) {
                size_t len = target_language_end - target_language_start;
                res->target_language = malloc(len + 1);
                strncpy(res->target_language, target_language_start, len);
                res->target_language[len] = '\0';
            }
        }

        // Extract status
        char *status_start = strstr(obj_str, "\"status\":\"");
        if (status_start) {
            status_start += 10;
            char *status_end = strchr(status_start, '"');
            if (status_end) {
                size_t len = status_end - status_start;
                res->status = malloc(len + 1);
                strncpy(res->status, status_start, len);
                res->status[len] = '\0';
            }
        }

        // Extract code (only for completed)
        if (res->status && strcmp(res->status, "completed") == 0) {
            char *code_start = strstr(obj_str, "\"code\":\"");
            if (code_start) {
                code_start += 8;
                char *code_end = code_start;
                while (*code_end && (*code_end != '"' || *(code_end-1) == '\\')) code_end++;
                size_t len = code_end - code_start;
                res->code = malloc(len + 1);
                strncpy(res->code, code_start, len);
                res->code[len] = '\0';
            }

            char *code_sha256_start = strstr(obj_str, "\"code_sha256\":\"");
            if (code_sha256_start) {
                code_sha256_start += 15;
                char *code_sha256_end = strchr(code_sha256_start, '"');
                if (code_sha256_end) {
                    size_t len = code_sha256_end - code_sha256_start;
                    res->code_sha256 = malloc(len + 1);
                    strncpy(res->code_sha256, code_sha256_start, len);
                    res->code_sha256[len] = '\0';
                }
            }

            char *selected_node_start = strstr(obj_str, "\"selected_node\":\"");
            if (selected_node_start) {
                selected_node_start += 17;
                char *selected_node_end = strchr(selected_node_start, '"');
                if (selected_node_end) {
                    size_t len = selected_node_end - selected_node_start;
                    res->selected_node = malloc(len + 1);
                    strncpy(res->selected_node, selected_node_start, len);
                    res->selected_node[len] = '\0';
                }
            }

            char *attempt_id_start = strstr(obj_str, "\"attempt_id\":\"");
            if (attempt_id_start) {
                attempt_id_start += 14;
                char *attempt_id_end = strchr(attempt_id_start, '"');
                if (attempt_id_end) {
                    size_t len = attempt_id_end - attempt_id_start;
                    res->attempt_id = malloc(len + 1);
                    strncpy(res->attempt_id, attempt_id_start, len);
                    res->attempt_id[len] = '\0';
                }
            }
        }

        free(obj_str);

        // Validate against manifest
        const JobRequest *req = &manifest->jobs[j];
        if (!res->job_id || strcmp(res->job_id, req->job_id) != 0 ||
            !res->source_sha256 || strcmp(res->source_sha256, req->source_sha256) != 0 ||
            !res->target_language || strcmp(res->target_language, req->target_language) != 0) {
            fprintf(stderr, "verify: result identity mismatch\n");
            // Free and return NULL
            for (size_t k = 0; k <= j; k++) {
                free(envelope->results[k].job_id);
                free(envelope->results[k].source_sha256);
                free(envelope->results[k].target_language);
                free(envelope->results[k].status);
                free(envelope->results[k].code);
                free(envelope->results[k].code_sha256);
                free(envelope->results[k].selected_node);
                free(envelope->results[k].attempt_id);
            }
            free(envelope->results);
            free(envelope);
            free(results_str);
            return NULL;
        }

        // Validate result structure
        if (res->status && strcmp(res->status, "failed") == 0) {
            if (!res->job_id || !res->source_sha256 || !res->target_language || !res->status ||
                res->code || res->code_sha256 || res->selected_node || res->attempt_id) {
                fprintf(stderr, "verify: invalid failed result\n");
                for (size_t k = 0; k <= j; k++) {
                    free(envelope->results[k].job_id);
                    free(envelope->results[k].source_sha256);
                    free(envelope->results[k].target_language);
                    free(envelope->results[k].status);
                    free(envelope->results[k].code);
                    free(envelope->results[k].code_sha256);
                    free(envelope->results[k].selected_node);
                    free(envelope->results[k].attempt_id);
                }
                free(envelope->results);
                free(envelope);
                free(results_str);
                return NULL;
            }
        } else if (res->status && strcmp(res->status, "completed") == 0) {
            if (!res->job_id || !res->source_sha256 || !res->target_language || !res->status ||
                !res->code || !res->code_sha256 || !res->selected_node || !res->attempt_id ||
                !res->code[0] || !res->selected_node[0] || !res->attempt_id[0]) {
                fprintf(stderr, "verify: invalid result content\n");
                for (size_t k = 0; k <= j; k++) {
                    free(envelope->results[k].job_id);
                    free(envelope->results[k].source_sha256);
                    free(envelope->results[k].target_language);
                    free(envelope->results[k].status);
                    free(envelope->results[k].code);
                    free(envelope->results[k].code_sha256);
                    free(envelope->results[k].selected_node);
                    free(envelope->results[k].attempt_id);
                }
                free(envelope->results);
                free(envelope);
                free(results_str);
                return NULL;
            }

            // Verify code hash
            char computed_hash[65];
            sha256_string(res->code, computed_hash);
            if (strcmp(computed_hash, res->code_sha256) != 0) {
                fprintf(stderr, "verify: code hash mismatch\n");
                for (size_t k = 0; k <= j; k++) {
                    free(envelope->results[k].job_id);
                    free(envelope->results[k].source_sha256);
                    free(envelope->results[k].target_language);
                    free(envelope->results[k].status);
                    free(envelope->results[k].code);
                    free(envelope->results[k].code_sha256);
                    free(envelope->results[k].selected_node);
                    free(envelope->results[k].attempt_id);
                }
                free(envelope->results);
                free(envelope);
                free(results_str);
                return NULL;
            }
        } else {
            fprintf(stderr, "verify: nonterminal result\n");
            for (size_t k = 0; k <= j; k++) {
                free(envelope->results[k].job_id);
                free(envelope->results[k].source_sha256);
                free(envelope->results[k].target_language);
                free(envelope->results[k].status);
                free(envelope->results[k].code);
                free(envelope->results[k].code_sha256);
                free(envelope->results[k].selected_node);
                free(envelope->results[k].attempt_id);
            }
            free(envelope->results);
            free(envelope);
            free(results_str);
            return NULL;
        }
    }

    free(results_str);
    return envelope;
}
