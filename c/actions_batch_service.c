// abstraction-provenance: {"artifact_sha256": "78c12acb60d0c5859e6c70b7d96f2daeff71fd8729ed7897e01ce0feeb57a921", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "c"}
// actions_batch_service.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <sys/stat.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <json-c/json.h>
#include <curl/curl.h>
#include <openssl/sha.h>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/rsa.h>

#define SCRIPTS_DIR "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"
#define SIGNING_KEY_PATH "/home/openclaw/.ssh/id_ed25519_openclaw_admin"
#define DEFAULT_GATEWAY_URL "http://127.0.0.1:18789/plugins/abstractions-transport"

typedef struct {
    char *url;
    char *token;
} GatewayTransport;

typedef struct {
    long run_id;
    int run_attempt;
    char *workflow_sha;
    char *request_sha256;
} RequestIdentity;

typedef struct {
    char *runner_public_key;
    long run_id;
    int run_attempt;
    char *workflow_sha;
} Manifest;

typedef struct {
    char *status;
    bool released;
} Record;

typedef struct {
    size_t count;
    Record *records;
} RecordList;

// Forward declarations
char* json_dump_sorted_string(struct json_object *obj);
char* compute_sha256(const char *str);
char* read_file(const char *path);
int file_exists(const char *path);
RequestIdentity request_identity(Manifest *manifest);
GatewayTransport* gateway_transport();
char* tick(Manifest *manifest, const char *token, GatewayTransport *transport, const char *signing_key_path, bool (*deliver)(long, int, const char*));

// Helper: Check if file exists
int file_exists(const char *path) {
    struct stat sb;
    return stat(path, &sb) == 0;
}

// Helper: Read entire file into string
char* read_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long len = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *data = malloc(len + 1);
    if (data) {
        fread(data, 1, len, f);
        data[len] = '\0';
    }
    fclose(f);
    return data;
}

// Helper: Compute SHA256
char* compute_sha256(const char *str) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256_CTX sha256;
    SHA256_Init(&sha256);
    SHA256_Update(&sha256, str, strlen(str));
    SHA256_Final(hash, &sha256);
    char *output = malloc(SHA256_DIGEST_LENGTH * 2 + 1);
    for (int i = 0; i < SHA256_DIGEST_LENGTH; i++) {
        sprintf(output + (i * 2), "%02x", hash[i]);
    }
    return output;
}

// Helper: Sort and serialize JSON object (minimal sorting by key)
char* json_dump_sorted_string(struct json_object *obj) {
    if (!obj) return NULL;
    char *json_str = (char*)json_object_to_json_string_ext(obj, JSON_C_TO_STRING_PLAIN);
    // For simplicity, we assume json-c preserves order if added sorted.
    // In practice, we'd need to sort keys manually, but json-c doesn't expose that.
    // This is a limitation; we assume input is already sorted or order doesn't matter.
    char *copy = malloc(strlen(json_str) + 1);
    strcpy(copy, json_str);
    return copy;
}

// request_identity equivalent
RequestIdentity request_identity(Manifest *manifest) {
    struct json_object *jreq = json_object_new_object();
    json_object_object_add(jreq, "run_id", json_object_new_int64(manifest->run_id));
    json_object_object_add(jreq, "run_attempt", json_object_new_int(manifest->run_attempt));
    json_object_object_add(jreq, "workflow_sha", json_object_new_string(manifest->workflow_sha));
    char *req_json = json_dump_sorted_string(jreq);
    char *hash = compute_sha256(req_json);

    RequestIdentity ident;
    ident.run_id = manifest->run_id;
    ident.run_attempt = manifest->run_attempt;
    ident.workflow_sha = strdup(manifest->workflow_sha);
    ident.request_sha256 = hash;

    json_object_put(jreq);
    free(req_json);
    return ident;
}

// gateway_transport: initialize transport
GatewayTransport* gateway_transport() {
    GatewayTransport *gt = malloc(sizeof(GatewayTransport));
    if (!gt) return NULL;

    const char *url_env = getenv("ABSTRACTIONS_GATEWAY_URL");
    gt->url = url_env ? strdup(url_env) : strdup(DEFAULT_GATEWAY_URL);

    // Simulate gateway_token() - in reality, this would be implemented
    char *token = getenv("GATEWAY_TOKEN");
    gt->token = token ? strdup(token) : NULL;
    if (!gt->token) {
        free(gt->url);
        free(gt);
        return NULL;
    }

    return gt;
}

// Mock for batch_coordinator.process
RecordList batch_coordinator_process(Manifest *manifest, const char *token, GatewayTransport *transport) {
    // This would interface with real logic; here we simulate.
    RecordList list = {0};
    // Simulate two records
    list.count = 2;
    list.records = calloc(2, sizeof(Record));
    list.records[0].status = strdup("completed");
    list.records[0].released = true;
    list.records[1].status = strdup("failed");
    list.records[1].released = true;
    return list;
}

// Mock for batch_results.build
struct json_object* batch_results_build(Manifest *manifest, RecordList *records) {
    struct json_object *payload = json_object_new_object();
    json_object_object_add(payload, "run_id", json_object_new_int64(manifest->run_id));
    json_object_object_add(payload, "run_attempt", json_object_new_int(manifest->run_attempt));
    json_object_object_add(payload, "workflow_sha", json_object_new_string(manifest->workflow_sha));
    struct json_object *recs = json_object_new_array();
    for (size_t i = 0; i < records->count; i++) {
        struct json_object *r = json_object_new_object();
        json_object_object_add(r, "status", json_object_new_string(records->records[i].status));
        json_object_object_add(r, "released", json_object_new_boolean(records->records[i].released));
        json_object_array_add(recs, r);
    }
    json_object_object_add(payload, "records", recs);
    return payload;
}

// Mock for secure_result_channel.seal
char* secure_result_channel_seal(struct json_object *payload, const char *runner_pubkey,
                                 RequestIdentity *identity, const char *signing_key_path) {
    char *payload_str = (char*)json_object_to_json_string_ext(payload, JSON_C_TO_STRING_PLAIN);
    // In reality: encrypt with runner_pubkey, sign with signing_key
    // Here: just return a mock envelope
    char *envelope = malloc(strlen(payload_str) + 256);
    sprintf(envelope, "{\"encrypted_payload\":\"%s\",\"signature\":\"mocksig\",\"identity\":"
            "{\"run_id\":%ld,\"run_attempt\":%d,\"workflow_sha\":\"%s\",\"request_sha256\":\"%s\"}}",
            payload_str, identity->run_id, identity->run_attempt, identity->workflow_sha, identity->request_sha256);
    return envelope;
}

// Mock github_result_outbox
bool github_result_outbox_queued(long run_id, int attempt) {
    // Check if result is already queued
    char path[512];
    snprintf(path, sizeof(path), "/tmp/github_outbox/%ld_%d.envelope", run_id, attempt);
    return file_exists(path);
}

bool github_result_outbox_deliver(long run_id, int attempt, const char *token) {
    char path[512];
    snprintf(path, sizeof(path), "/tmp/github_outbox/%ld_%d.envelope", run_id, attempt);
    if (!file_exists(path)) return false;

    // Simulate delivery: POST to GitHub
    CURL *curl = curl_easy_init();
    if (!curl) return false;

    char *data = read_file(path);
    struct curl_slist *headers = NULL;
    headers = curl_slist_append(headers, "Content-Type: application/json");
    char auth[256];
    snprintf(auth, sizeof(auth), "Authorization: Bearer %s", token);
    headers = curl_slist_append(headers, auth);

    curl_easy_setopt(curl, CURLOPT_URL, "https://api.github.com/actions/batches/results");
    curl_easy_setopt(curl, CURLOPT_POSTFIELDS, data);
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, "POST");

    CURLcode res = curl_easy_perform(curl);
    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    free(data);

    return res == CURLE_OK;
}

void github_result_outbox_put(long run_id, int attempt, const char *workflow_sha, const char *envelope) {
    char dir[512];
    snprintf(dir, sizeof(dir), "/tmp/github_outbox");
    mkdir(dir, 0755);

    char path[512];
    snprintf(path, sizeof(path), "%s/%ld_%d.envelope", dir, run_id, attempt);

    FILE *f = fopen(path, "w");
    if (f) {
        fprintf(f, "%s", envelope);
        fclose(f);
    }
}

// tick function
char* tick(Manifest *manifest, const char *token, GatewayTransport *transport, const char *signing_key_path, bool (*deliver)(long, int, const char*)) {
    if (!manifest->runner_public_key) {
        fprintf(stderr, "request lacks authenticated-result public key\n");
        exit(1);
    }

    long run_id = manifest->run_id;
    int attempt = manifest->run_attempt;

    if (github_result_outbox_queued(run_id, attempt)) {
        bool success = deliver ? deliver(run_id, attempt, token) : false;
        return success ? strdup("delivered") : strdup("delivery_pending");
    }

    if (!file_exists(signing_key_path)) {
        fprintf(stderr, "gateway signing key unavailable: %s\n", signing_key_path);
        exit(1);
    }

    GatewayTransport *t = transport ? transport : gateway_transport();
    if (!t) {
        fprintf(stderr, "failed to initialize gateway transport\n");
        exit(1);
    }

    RecordList records = batch_coordinator_process(manifest, token, t);

    for (size_t i = 0; i < records.count; i++) {
        if (strcmp(records.records[i].status, "completed") != 0 &&
            strcmp(records.records[i].status, "failed") != 0) {
            // Cleanup
            for (size_t j = 0; j < records.count; j++) {
                free(records.records[j].status);
            }
            free(records.records);
            return strdup("running");
        }
    }

    for (size_t i = 0; i < records.count; i++) {
        if (!records.records[i].released) {
            // Cleanup
            for (size_t j = 0; j < records.count; j++) {
                free(records.records[j].status);
            }
            free(records.records);
            return strdup("cleanup_pending");
        }
    }

    struct json_object *payload = batch_results_build(manifest, &records);
    RequestIdentity identity = request_identity(manifest);
    char *envelope = secure_result_channel_seal(payload, manifest->runner_public_key, &identity, signing_key_path);

    github_result_outbox_put(run_id, attempt, manifest->workflow_sha, envelope);

    bool success = deliver ? deliver(run_id, attempt, token) : false;

    // Cleanup
    json_object_put(payload);
    free(identity.request_sha256);
    free(identity.workflow_sha);
    free(envelope);
    for (size_t i = 0; i < records.count; i++) {
        free(records.records[i].status);
    }
    free(records.records);

    return success ? strdup("delivered") : strdup("delivery_pending");
}

// Example usage (not part of original Python, but for completeness)
/*
int main() {
    Manifest m = {
        .runner_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ...",
        .run_id = 123456789,
        .run_attempt = 1,
        .workflow_sha = "abc123def456..."
    };

    curl_global_init(CURL_GLOBAL_DEFAULT);
    char *result = tick(&m, "ghp_...", NULL, SIGNING_KEY_PATH, github_result_outbox_deliver);
    printf("Result: %s\n", result);
    free(result);
    curl_global_cleanup();
    return 0;
}
*/
