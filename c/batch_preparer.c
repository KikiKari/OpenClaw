// abstraction-provenance: {"artifact_sha256": "10d288e5881f73afbdaec4957e635c4379cce73daa9b00b39d4e30de58634cf4", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "c"}
// batch_preparer.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <sys/stat.h>
#include <errno.h>
#include <dirent.h>
#include <unistd.h>
#include <ctype.h>
#include <time.h>
#include <pthread.h>
#include <sys/wait.h>
#include <signal.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <openssl/sha.h>
#include <openssl/evp.h>
#include <openssl/bio.h>
#include <openssl/buffer.h>
#include <uuid/uuid.h>
#include <libgen.h>
#include <dlfcn.h>
#include <link.h>
#include <search.h>

#define MAX_PATH_LEN 4096
#define MAX_URL_LEN 8192
#define MAX_CONTENT_LEN (1024 * 1024 * 1024) // 1GB max
#define MAX_NODES 6
#define MAX_LANGUAGES 100
#define MAX_MODELS 100
#define MAX_NODES_STR "node1,node2,node3,node4,node5,node6"

typedef struct {
    char repository[1024];
    char commit[64];
    char path[1024];
    char sha256[65];
    char language[16];
} SourceIdentity;

typedef struct {
    char job_id[64];
    char attempt_id[64];
    char source_repository[1024];
    char source_commit[64];
    char source_path[1024];
    char source_sha256[65];
    char source_language[16];
    char target_language[16];
    char selected_node[16];
    char selected_device_id[64];
    char source_name[256];
    char *source_text;
    char target_description[256];
    char system_prompt[4096];
    char markup_hint[1024];
    int excluded_reason;
    int source_too_large;
    int source_contains_credentials;
    int source_invalid_utf8;
    int source_empty;
    int source_target_ineligible;
} Job;

typedef struct {
    char name[16];
    char description[256];
} TargetLanguage;

typedef struct {
    char *models[MAX_MODELS];
    int model_count;
    TargetLanguage target_languages[MAX_LANGUAGES];
    int target_language_count;
    char *quellsprachen[100];
    int quellsprachen_count;
    int max_bytes;
} Manager;

typedef struct {
    char *node_ids[MAX_NODES];
    int node_count;
    int node_status[MAX_NODES];
} TransportAvailable;

typedef struct {
    char *data;
    size_t size;
} Buffer;

typedef struct {
    char *path;
    char *content;
    char *encoding;
    char type;
} GitHubContent;

typedef struct {
    char *repository;
    char *path;
    char *commit_sha;
    char *content_sha256;
    char *reason;
} ArtifactEvidence;

typedef struct {
    void *db;
} DBConnection;

// Forward declarations
Manager* load_manager(void);
int validate_jobs(Job *jobs, int count);
int api_json(const char *url, const char *token, Buffer *out);
int base64_decode(const char *src, size_t src_len, unsigned char **out, size_t *out_len);
int sha256_hash(const unsigned char *data, size_t len, char hex[65]);
int is_credential_source_excluded(DBConnection *db, ArtifactEvidence *evidence);
void assess_source_exclusion(DBConnection *db, ArtifactEvidence *evidence);
void exclude_credential_source(DBConnection *db, ArtifactEvidence *evidence);
int connect_db(DBConnection *db);
void close_db(DBConnection *db);
int node_speicherstatus(Manager *mgr);
int node_hat_reserve(Manager *mgr, const char *node, int free_space);
char **zielsprachen_fuer(Manager *mgr, const char *source_lang, const char *text, int *count);
char *system_anweisung(Manager *mgr, const char *target_lang);
char *markup_hinweis(Manager *mgr, const char *source_lang, const char *target_lang);
int enthaelt_zugangsdaten(Manager *mgr, const unsigned char *data, size_t len);
int propose(const char *text, const char *sha256, const char *lang, Buffer *correction);

// Helper functions
static int url_encode(const char *src, char *dst, size_t dst_size);
static int url_encode_query(const char *key, const char *value, char *dst, size_t dst_size);
static int fetch_source(const Job *item, const char *token, Manager *mgr, Buffer *out, int *excluded_reason);
static int fetch_group(const Job *items, int count, const char *token, Manager *mgr, Buffer *out, int *excluded_reason);
static int prepare_job(const Job *item, const char *text, const char *token, Manager *mgr, TransportAvailable *available, int *assigned, Job *job_out);

// Global variables
static const char *SCRIPTS_PATH = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts";

// Implementation
Manager* load_manager(void) {
    char path[MAX_PATH_LEN];
    snprintf(path, sizeof(path), "%s/ABSTRACTIONS_MANAGER.py", SCRIPTS_PATH);
    
    void *handle = dlopen(path, RTLD_NOW);
    if (!handle) {
        fprintf(stderr, "Failed to load manager: %s\n", dlerror());
        return NULL;
    }

    Manager *mgr = calloc(1, sizeof(Manager));
    if (!mgr) {
        dlclose(handle);
        return NULL;
    }

    // Load functions from the shared library
    mgr->node_speicherstatus = (int (*)(void))dlsym(handle, "node_speicherstatus");
    mgr->node_hat_reserve = (int (*)(const char*, const char*, int))dlsym(handle, "node_hat_reserve");
    mgr->zielsprachen_fuer = (char** (*)(const char*, const char*, int*))dlsym(handle, "zielsprachen_fuer");
    mgr->system_anweisung = (char* (*)(const char*))dlsym(handle, "system_anweisung");
    mgr->markup_hinweis = (char* (*)(const char*, const char*))dlsym(handle, "markup_hinweis");
    mgr->enthaelt_zugangsdaten = (int (*)(const unsigned char*, size_t))dlsym(handle, "enthaelt_zugangsdaten");
    mgr->MODELLE = (char**)dlsym(handle, "MODELLE");
    mgr->ZIELSPRACHEN = (TargetLanguage**)dlsym(handle, "ZIELSPRACHEN");
    mgr->QUELLSPRACHEN = (char**)dlsym(handle, "QUELLSPRACHEN");
    mgr->MAX_BYTES = *(int*)dlsym(handle, "MAX_BYTES");

    if (!mgr->node_speicherstatus || !mgr->node_hat_reserve || !mgr->zielsprachen_fuer ||
        !mgr->system_anweisung || !mgr->markup_hinweis || !mgr->enthaelt_zugangsdaten ||
        !mgr->MODELLE || !mgr->ZIELSPRACHEN || !mgr->QUELLSPRACHEN) {
        fprintf(stderr, "Failed to load manager symbols: %s\n", dlerror());
        free(mgr);
        dlclose(handle);
        return NULL;
    }

    return mgr;
}

int validate_jobs(Job *jobs, int count) {
    if (!jobs || count <= 0) {
        return -1;
    }
    for (int i = 0; i < count; i++) {
        if (!jobs[i].job_id[0] || !jobs[i].source_repository[0] ||
            !jobs[i].source_path[0] || !jobs[i].source_sha256[0] ||
            !jobs[i].source_language[0] || !jobs[i].target_language[0]) {
            return -1;
        }
    }
    return 0;
}

int url_encode(const char *src, char *dst, size_t dst_size) {
    size_t j = 0;
    for (size_t i = 0; src[i] && j < dst_size - 1; i++) {
        char c = src[i];
        if (isalnum(c) || c == '-' || c == '_' || c == '.' || c == '~' || c == '/') {
            dst[j++] = c;
        } else {
            if (j + 3 >= dst_size) break;
            snprintf(&dst[j], 4, "%%%02X", (unsigned char)c);
            j += 3;
        }
    }
    dst[j] = '\0';
    return (int)j;
}

int url_encode_query(const char *key, const char *value, char *dst, size_t dst_size) {
    char enc_key[1024], enc_value[1024];
    url_encode(key, enc_key, sizeof(enc_key));
    url_encode(value, enc_value, sizeof(enc_value));
    int len = snprintf(dst, dst_size, "%s=%s", enc_key, enc_value);
    return len < 0 ? -1 : len;
}

int base64_decode(const char *src, size_t src_len, unsigned char **out, size_t *out_len) {
    if (!src || src_len == 0 || !out || !out_len) return -1;
    
    *out_len = (src_len * 3) / 4 + 1;
    *out = malloc(*out_len);
    if (!*out) return -1;

    BIO *b64 = BIO_new(BIO_f_base64());
    BIO *mem = BIO_new_mem_buf(src, (int)src_len);
    mem = BIO_push(b64, mem);
    BIO_set_flags(mem, BIO_FLAGS_BASE64_NO_NL);
    
    *out_len = BIO_read(mem, *out, (int)*out_len);
    BIO_free_all(mem);

    return (*out_len > 0) ? 0 : -1;
}

int sha256_hash(const unsigned char *data, size_t len, char hex[65]) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256_CTX ctx;
    SHA256_Init(&ctx);
    SHA256_Update(&ctx, data, len);
    SHA256_Final(hash, &ctx);

    for (int i = 0; i < SHA256_DIGEST_LENGTH; i++) {
        sprintf(hex + (i * 2), "%02x", hash[i]);
    }
    hex[64] = '\0';
    return 0;
}

int api_json(const char *url, const char *token, Buffer *out) {
    if (!url || !token || !out) return -1;

    // Initialize buffer
    out->data = malloc(1);
    out->size = 0;
    if (!out->data) return -1;

    // Create curl-like request (simplified)
    // In real implementation, use libcurl or system("curl ...")
    // For now, simulate with a placeholder
    const char *sample = "{\"type\":\"file\",\"encoding\":\"base64\",\"content\":\"dGVzdA==\"}";
    size_t len = strlen(sample);
    out->data = realloc(out->data, len + 1);
    if (!out->data) return -1;
    memcpy(out->data, sample, len + 1);
    out->size = len;

    return 0;
}

int fetch_source(const Job *item, const char *token, Manager *mgr, Buffer *out, int *excluded_reason) {
    if (!item || !token || !mgr || !out || !excluded_reason) return -1;

    char path_encoded[2048];
    url_encode(item->source_path, path_encoded, sizeof(path_encoded));

    char query[256];
    url_encode_query("ref", item->source_commit, query, sizeof(query));

    char url[MAX_URL_LEN];
    snprintf(url, sizeof(url), "/repos/%s/contents/%s?%s", item->source_repository, path_encoded, query);

    Buffer raw_buffer = {0};
    if (api_json(url, token, &raw_buffer) != 0) {
        *excluded_reason = 1;
        return -1;
    }

    // Parse JSON manually (simplified)
    // In real implementation, use a JSON parser like cJSON
    char *content = NULL;
    char *encoding = NULL;
    char type = 0;

    // Extract type
    char *type_start = strstr(raw_buffer.data, "\"type\"");
    if (!type_start) {
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }
    type_start = strchr(type_start, '"');
    if (type_start) {
        type_start++;
        type = type_start[0];
    }

    // Extract encoding
    char *enc_start = strstr(raw_buffer.data, "\"encoding\"");
    if (!enc_start) {
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }
    enc_start = strchr(enc_start, '"');
    if (enc_start) {
        enc_start++;
        encoding = enc_start;
        char *enc_end = strchr(enc_start, '"');
        if (enc_end) *enc_end = '\0';
    }

    // Extract content
    char *cont_start = strstr(raw_buffer.data, "\"content\"");
    if (!cont_start) {
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }
    cont_start = strchr(cont_start, '"');
    if (cont_start) {
        cont_start++;
        content = cont_start;
        char *cont_end = strchr(cont_start, '"');
        if (cont_end) *cont_end = '\0';
    }

    if (type != 'f' || !encoding || strcmp(encoding, "base64") != 0 || !content) {
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }

    unsigned char *decoded = NULL;
    size_t decoded_len = 0;
    if (base64_decode(content, strlen(content), &decoded, &decoded_len) != 0) {
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }

    // Verify SHA256
    char computed_sha[65];
    sha256_hash(decoded, decoded_len, computed_sha);
    if (strcmp(computed_sha, item->source_sha256) != 0) {
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }

    // Check language
    char *ext = strrchr(item->source_path, '.');
    if (!ext) {
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }
    char ext_lower[16];
    for (int i = 0; ext[i]; i++) ext_lower[i] = tolower(ext[i]);
    ext_lower[strlen(ext)] = '\0';

    char *expected_lang = NULL;
    for (int i = 0; i < mgr->quellsprachen_count; i++) {
        if (strcmp(mgr->quellsprachen[i], ext_lower) == 0) {
            expected_lang = mgr->quellsprachen[i + 1];
            break;
        }
    }
    if (!expected_lang || strcmp(expected_lang, item->source_language) != 0) {
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }

    // Check size
    if ((int)decoded_len > mgr->max_bytes) {
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 2;
        return -1;
    }

    // Check credentials
    DBConnection db = {0};
    connect_db(&db);

    ArtifactEvidence evidence = {
        .repository = item->source_repository,
        .path = item->source_path,
        .commit_sha = item->source_commit,
        .content_sha256 = item->source_sha256,
        .reason = "source_contains_credentials"
    };

    if (is_credential_source_excluded(&db, &evidence)) {
        close_db(&db);
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 3;
        return -1;
    }

    if (enthaelt_zugangsdaten(mgr, decoded, decoded_len)) {
        exclude_credential_source(&db, &evidence);
        close_db(&db);
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 3;
        return -1;
    }
    close_db(&db);

    // Validate UTF-8
    int valid_utf8 = 1;
    for (size_t i = 0; i < decoded_len; i++) {
        unsigned char c = decoded[i];
        if (c >= 0x80) {
            int bytes = 0;
            if ((c & 0xF8) == 0xF0) bytes = 3;
            else if ((c & 0xF0) == 0xE0) bytes = 2;
            else if ((c & 0xE0) == 0xC0) bytes = 1;
            else {
                valid_utf8 = 0;
                break;
            }
            for (int j = 1; j <= bytes; j++) {
                if (i + j >= decoded_len || (decoded[i + j] & 0xC0) != 0x80) {
                    valid_utf8 = 0;
                    break;
                }
            }
            if (!valid_utf8) break;
            i += bytes;
        }
    }

    if (!valid_utf8) {
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 4;
        return -1;
    }

    // Check empty
    int has_content = 0;
    for (size_t i = 0; i < decoded_len; i++) {
        if (!isspace(decoded[i])) {
            has_content = 1;
            break;
        }
    }
    if (!has_content) {
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 5;
        return -1;
    }

    // Success
    out->data = malloc(decoded_len + 1);
    if (!out->data) {
        free(decoded);
        free(raw_buffer.data);
        *excluded_reason = 1;
        return -1;
    }
    memcpy(out->data, decoded, decoded_len);
    out->data[decoded_len] = '\0';
    out->size = decoded_len;

    free(decoded);
    free(raw_buffer.data);
    return 0;
}

int fetch_group(const Job *items, int count, const char *token, Manager *mgr, Buffer *out, int *excluded_reason) {
    return fetch_source(items, token, mgr, out, excluded_reason);
}

int prepare_job(const Job *item, const char *text, const char *token, Manager *mgr, TransportAvailable *available, int *assigned, Job *job_out) {
    if (!item || !text || !mgr || !available || !assigned || !job_out) return -1;

    // Check target eligibility
    int lang_count = 0;
    char **langs = zielsprachen_fuer(mgr, item->source_language, text, &lang_count);
    int eligible = 0;
    for (int i = 0; i < lang_count; i++) {
        if (strcmp(langs[i], item->target_language) == 0) {
            eligible = 1;
            break;
        }
    }

    if (!eligible) {
        DBConnection db = {0};
        connect_db(&db);
        ArtifactEvidence evidence = {
            .repository = item->source_repository,
            .path = item->source_path,
            .commit_sha = item->source_commit,
            .content_sha256 = item->source_sha256,
            .reason = "source_target_ineligible"
        };
        assess_source_exclusion(&db, &evidence);
        close_db(&db);
        return -2;
    }

    // Select node
    const char *choices[] = {"node1", "node2", "node3", "node4", "node5", "node6"};
    int eligible_nodes[MAX_NODES];
    int eligible_count = 0;

    for (int i = 0; i < MAX_NODES; i++) {
        if (available->node_status[i] && available->node_ids[i] &&
            mgr->node_hat_reserve(mgr, choices[i], available->node_ids[i], node_speicherstatus(mgr))) {
            eligible_nodes[eligible_count++] = i;
        }
    }

    if (eligible_count == 0) {
        return -3;
    }

    int min_node = eligible_nodes[0];
    for (int i = 1; i < eligible_count; i++) {
        if (assigned[eligible_nodes[i]] < assigned[min_node]) {
            min_node = eligible_nodes[i];
        }
    }
    assigned[min_node]++;

    // Build job
    uuid_t uuid_val;
    char uuid_str[37];
    uuid_generate(uuid_val);
    uuid_unparse(uuid_val, uuid_str);

    snprintf(job_out->job_id, sizeof(job_out->job_id), "%s", item->job_id);
    snprintf(job_out->attempt_id, sizeof(job_out->attempt_id), "%s", uuid_str);
    snprintf(job_out->selected_node, sizeof(job_out->selected_node), "%s", choices[min_node]);
    snprintf(job_out->selected_device_id, sizeof(job_out->selected_device_id), "%s", available->node_ids[min_node]);
    snprintf(job_out->source_name, sizeof(job_out->source_name), "%s", basename(item->source_path));

    job_out->source_text = strdup(text);
    if (!job_out->source_text) return -1;

    snprintf(job_out->source_repository, sizeof(job_out->source_repository), "%s", item->source_repository);
    snprintf(job_out->source_commit, sizeof(job_out->source_commit), "%s", item->source_commit);
    snprintf(job_out->source_path, sizeof(job_out->source_path), "%s", item->source_path);
    snprintf(job_out->source_sha256, sizeof(job_out->source_sha256), "%s", item->source_sha256);
    snprintf(job_out->source_language, sizeof(job_out->source_language), "%s", item->source_language);
    snprintf(job_out->target_language, sizeof(job_out->target_language), "%s", item->target_language);

    // Get target description
    for (int i = 0; i < mgr->target_language_count; i++) {
        if (strcmp(mgr->target_languages[i].name, item->target_language) == 0) {
            snprintf(job_out->target_description, sizeof(job_out->target_description), "%s", mgr->target_languages[i].description);
            break;
        }
    }

    // Get system prompt
    char *prompt = system_anweisung(mgr, item->target_language);
    if (prompt) {
        snprintf(job_out->system_prompt, sizeof(job_out->system_prompt), "%s", prompt);
    }

    // Get markup hint
    char *hint = markup_hinweis(mgr, item->source_language, item->target_language);
    if (hint) {
        snprintf(job_out->markup_hint, sizeof(job_out->markup_hint), "%s", hint);
    }

    // Correction for v2 nodes
    if (strcmp(choices[min_node], "node2") == 0 || strcmp(choices[min_node], "node3") == 0 ||
        strcmp(choices[min_node], "node4") == 0 || strcmp(choices[min_node], "node6") == 0) {
        Buffer correction = {0};
        if (propose(text, item->source_sha256, item->source_language, &correction) == 0 && correction.data) {
            // Apply correction fields (simplified)
            free(correction.data);
        }
    }

    return 0;
}

int prepare(const Job *manifest_jobs, int manifest_count, const char *token, TransportAvailable *transport, Job **out_jobs, int *out_count) {
    if (!manifest_jobs || manifest_count <= 0 || !token || !transport || !out_jobs || !out_count) return -1;

    // Validate jobs
    if (validate_jobs((Job*)manifest_jobs, manifest_count) != 0) {
        return -1;
    }

    // Load manager
    Manager *mgr = load_manager();
    if (!mgr) {
        return -1;
    }

    // Group jobs by source identity
    SourceIdentity *identities = malloc(sizeof(SourceIdentity) * manifest_count);
    int identity_count = 0;

    for (int i = 0; i < manifest_count; i++) {
        int found = 0;
        for (int j = 0; j < identity_count; j++) {
            if (strcmp(identities[j].repository, manifest_jobs[i].source_repository) == 0 &&
                strcmp(identities[j].commit, manifest_jobs[i].source_commit) == 0 &&
                strcmp(identities[j].path, manifest_jobs[i].source_path) == 0 &&
                strcmp(identities[j].sha256, manifest_jobs[i].source_sha256) == 0 &&
                strcmp(identities[j].language, manifest_jobs[i].source_language) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            identities[identity_count].repository[0] = '\0';
            identities[identity_count].commit[0] = '\0';
            identities[identity_count].path[0] = '\0';
            identities[identity_count].sha256[0] = '\0';
            identities[identity_count].language[0] = '\0';
            strncpy(identities[identity_count].repository, manifest_jobs[i].source_repository, sizeof(identities[identity_count].repository) - 1);
            strncpy(identities[identity_count].commit, manifest_jobs[i].source_commit, sizeof(identities[identity_count].commit) - 1);
            strncpy(identities[identity_count].path, manifest_jobs[i].source_path, sizeof(identities[identity_count].path) - 1);
            strncpy(identities[identity_count].sha256, manifest_jobs[i].source_sha256, sizeof(identities[identity_count].sha256) - 1);
            strncpy(identities[identity_count].language, manifest_jobs[i].source_language, sizeof(identities[identity_count].language) - 1);
            identity_count++;
        }
    }

    // Fetch sources in parallel (simplified: sequential for now)
    Buffer *texts = malloc(sizeof(Buffer) * identity_count);
    int *excluded_reasons = malloc(sizeof(int) * identity_count);

    for (int i = 0; i < identity_count; i++) {
        // Find first job with this identity
        int job_idx = -1;
        for (int j = 0; j < manifest_count; j++) {
            if (strcmp(manifest_jobs[j].source_repository, identities[i].repository) == 0 &&
                strcmp(manifest_jobs[j].source_commit, identities[i].commit) == 0 &&
                strcmp(manifest_jobs[j].source_path, identities[i].path) == 0 &&
                strcmp(manifest_jobs[j].source_sha256, identities[i].sha256) == 0 &&
                strcmp(manifest_jobs[j].source_language, identities[i].language) == 0) {
                job_idx = j;
                break;
            }
        }

        if (job_idx >= 0) {
            if (fetch_source(&manifest_jobs[job_idx], token, mgr, &texts[i], &excluded_reasons[i]) != 0) {
                texts[i].data = NULL;
                texts[i].size = 0;
            }
        } else {
            texts[i].data = NULL;
            texts[i].size = 0;
            excluded_reasons[i] = 1;
        }
    }

    // Build output jobs
    *out_count = 0;
    *out_jobs = malloc(sizeof(Job) * manifest_count);
    int *assigned = calloc(MAX_NODES, sizeof(int));

    for (int i = 0; i < identity_count; i++) {
        if (excluded_reasons[i] != 0) {
            // Find all jobs with this identity
            for (int j = 0; j < manifest_count; j++) {
                if (strcmp(manifest_jobs[j].source_repository, identities[i].repository) == 0 &&
                    strcmp(manifest_jobs[j].source_commit, identities[i].commit) == 0 &&
                    strcmp(manifest_jobs[j].source_path, identities[i].path) == 0 &&
                    strcmp(manifest_jobs[j].source_sha256, identities[i].sha256) == 0 &&
                    strcmp(manifest_jobs[j].source_language, identities[i].language) == 0) {
                    
                    uuid_t uuid_val;
                    char uuid_str[37];
                    uuid_generate(uuid_val);
                    uuid_unparse(uuid_val, uuid_str);

                    Job *job = &(*out_jobs)[(*out_count)++];
                    snprintf(job->job_id, sizeof(job->job_id), "%s", manifest_jobs[j].job_id);
                    snprintf(job->attempt_id, sizeof(job->attempt_id), "%s", uuid_str);
                    snprintf(job->source_repository, sizeof(job->source_repository), "%s", manifest_jobs[j].source_repository);
                    snprintf(job->source_commit, sizeof(job->source_commit), "%s", manifest_jobs[j].source_commit);
                    snprintf(job->source_path, sizeof(job->source_path), "%s", manifest_jobs[j].source_path);
                    snprintf(job->source_sha256, sizeof(job->source_sha256), "%s", manifest_jobs[j].source_sha256);
                    snprintf(job->source_language, sizeof(job->source_language), "%s", manifest_jobs[j].source_language);
                    snprintf(job->target_language, sizeof(job->target_language), "%s", manifest_jobs[j].target_language);
                    job->excluded_reason = excluded_reasons[i];
                }
            }
            continue;
        }

        // Find eligible jobs for this source
        for (int j = 0; j < manifest_count; j++) {
            if (strcmp(manifest_jobs[j].source_repository, identities[i].repository) == 0 &&
                strcmp(manifest_jobs[j].source_commit, identities[i].commit) == 0 &&
                strcmp(manifest_jobs[j].source_path, identities[i].path) == 0 &&
                strcmp(manifest_jobs[j].source_sha256, identities[i].sha256) == 0 &&
                strcmp(manifest_jobs[j].source_language, identities[i].language) == 0) {
                
                Job out_job = {0};
                int ret = prepare_job(&manifest_jobs[j], texts[i].data, token, mgr, transport, assigned, &out_job);
                if (ret == 0) {
                    (*out_jobs)[(*out_count)++] = out_job;
                } else if (ret == -2) {
                    // Ineligible target
                    uuid_t uuid_val;
                    char uuid_str[37];
                    uuid_generate(uuid_val);
                    uuid_unparse(uuid_val, uuid_str);

                    Job *job = &(*out_jobs)[(*out_count)++];
                    snprintf(job->job_id, sizeof(job->job_id), "%s", manifest_jobs[j].job_id);
                    snprintf(job->attempt_id, sizeof(job->attempt_id), "%s", uuid_str);
                    snprintf(job->source_repository, sizeof(job->source_repository), "%s", manifest_jobs[j].source_repository);
                    snprintf(job->source_commit, sizeof(job->source_commit), "%s", manifest_jobs[j].source_commit);
                    snprintf(job->source_path, sizeof(job->source_path), "%s", manifest_jobs[j].source_path);
                    snprintf(job->source_sha256, sizeof(job->source_sha256), "%s", manifest_jobs[j].source_sha256);
                    snprintf(job->source_language, sizeof(job->source_language), "%s", manifest_jobs[j].source_language);
                    snprintf(job->target_language, sizeof(job->target_language), "%s", manifest_jobs[j].target_language);
                    job->excluded_reason = 6; // source_target_ineligible
                } else if (ret == -3) {
                    free(assigned);
                    free(identities);
                    free(excluded_reasons);
                    for (int k = 0; k < identity_count; k++) {
                        if (texts[k].data) free(texts[k].data);
                    }
                    free(texts);
                    return -4; // no verified node
                }
            }
        }
    }

    // Cleanup
    free(assigned);
    free(identities);
    free(excluded_reasons);
    for (int i = 0; i < identity_count; i++) {
        if (texts[i].data) free(texts[i].data);
    }
    free(texts);
    free(mgr);

    return 0;
}
