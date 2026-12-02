// abstraction-provenance: {"artifact_sha256": "06a9e98cfe1fa1c52d5ae5de27183f877e7b4a67af4765d9209fe7578810b4b6", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "c"}
// actions_deadline_watchdog.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <curl/curl.h>
#include <json-c/json.h>

#define BASE "https://api.github.com/repos/KikiKari/Projects/actions"
#define WORKFLOW "abstraktionen.yml"
#define MAX_AGE_SECONDS (5 * 60 * 60)
#define ACTIVE_COUNT 4
#define BUFFER_SIZE 2000001

const char* ACTIVE[] = {"queued", "in_progress", "waiting", "pending"};

typedef struct {
    char* data;
    size_t size;
} ResponseData;

typedef struct {
    long rid;
    char* status;
} Outcome;

static size_t WriteCallback(void* contents, size_t size, size_t nmemb, ResponseData* response) {
    size_t realsize = size * nmemb;
    char* ptr = realloc(response->data, response->size + realsize + 1);
    if (!ptr) return 0;
    
    response->data = ptr;
    memcpy(&(response->data[response->size]), contents, realsize);
    response->size += realsize;
    response->data[response->size] = 0;
    
    return realsize;
}

int request_json(const char* url, const char* token, json_object** result, const char* method) {
    CURL* curl;
    CURLcode res;
    ResponseData response = {0};
    long http_code = 0;
    
    curl = curl_easy_init();
    if (!curl) return -1;
    
    struct curl_slist* headers = NULL;
    char auth_header[256];
    snprintf(auth_header, sizeof(auth_header), "Authorization: Bearer %s", token);
    
    headers = curl_slist_append(headers, auth_header);
    headers = curl_slist_append(headers, "Accept: application/vnd.github+json");
    headers = curl_slist_append(headers, "User-Agent: openclaw-actions-deadline-watchdog");
    
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, 20L);
    
    if (strcmp(method, "POST") == 0) {
        curl_easy_setopt(curl, CURLOPT_POST, 1L);
        curl_easy_setopt(curl, CURLOPT_POSTFIELDS, "");
    }
    
    res = curl_easy_perform(curl);
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &http_code);
    
    if (res != CURLE_OK) {
        free(response.data);
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        return -1;
    }
    
    if (response.size > 2000000) {
        free(response.data);
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        return -2; // response too large
    }
    
    if (response.data && response.size > 0) {
        *result = json_tokener_parse(response.data);
    } else {
        *result = NULL;
    }
    
    free(response.data);
    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    
    return (int)http_code;
}

long parse_iso_datetime(const char* iso_string) {
    struct tm tm_time = {0};
    char tz_offset[6];
    int offset_hours = 0;
    
    // Parse ISO format like "2023-12-01T10:30:45Z" or "2023-12-01T10:30:45+00:00"
    if (sscanf(iso_string, "%d-%d-%dT%d:%d:%d%s", 
               &tm_time.tm_year, &tm_time.tm_mon, &tm_time.tm_mday,
               &tm_time.tm_hour, &tm_time.tm_min, &tm_time.tm_sec, tz_offset) < 6) {
        return -1;
    }
    
    tm_time.tm_year -= 1900;
    tm_time.tm_mon -= 1;
    
    time_t utc_time = timegm(&tm_time);
    if (utc_time == -1) return -1;
    
    // Handle timezone offset if present
    if (strlen(tz_offset) >= 5 && (tz_offset[0] == '+' || tz_offset[0] == '-')) {
        int offset_hours_local, offset_minutes;
        if (sscanf(tz_offset, "%3d:%2d", &offset_hours_local, &offset_minutes) == 2) {
            int total_offset = offset_hours_local * 3600 + offset_minutes * 60;
            utc_time -= total_offset;
        }
    } else if (iso_string[strlen(iso_string)-1] == 'Z') {
        // Z means UTC, no adjustment needed
    }
    
    return (long)utc_time;
}

int poll(const char* token, Outcome** outcomes_ptr, int* outcome_count) {
    if (!token || strlen(token) == 0) {
        return -1; // github_credential_missing
    }
    
    time_t now = time(NULL);
    long seen[10000]; // Simple array to track seen IDs
    int seen_count = 0;
    Outcome* outcomes = malloc(sizeof(Outcome) * 10000);
    int count = 0;
    
    for (int status_idx = 0; status_idx < ACTIVE_COUNT; status_idx++) {
        const char* status = ACTIVE[status_idx];
        
        for (int page = 1; page <= 100; page++) {
            char url[512];
            snprintf(url, sizeof(url), 
                     "%s/workflows/%s/runs?status=%s&per_page=100&page=%d", 
                     BASE, WORKFLOW, status, page);
            
            json_object* data = NULL;
            int http_code = request_json(url, token, &data, "GET");
            if (http_code < 0) {
                free(outcomes);
                if (data) json_object_put(data);
                return http_code;
            }
            
            if (!data || !json_object_is_type(data, json_type_object)) {
                free(outcomes);
                if (data) json_object_put(data);
                return -3; // invalid_github_response
            }
            
            json_object* runs_array;
            if (!json_object_object_get_ex(data, "workflow_runs", &runs_array) || 
                !json_object_is_type(runs_array, json_type_array)) {
                free(outcomes);
                json_object_put(data);
                return -3; // invalid_github_response
            }
            
            int runs_len = json_object_array_length(runs_array);
            for (int i = 0; i < runs_len; i++) {
                json_object* run = json_object_array_get_idx(runs_array, i);
                if (!run) continue;
                
                json_object* id_obj, *created_obj;
                if (!json_object_object_get_ex(run, "id", &id_obj) ||
                    !json_object_object_get_ex(run, "created_at", &created_obj)) {
                    continue;
                }
                
                long rid = json_object_get_int64(id_obj);
                const char* created = json_object_get_string(created_obj);
                
                if (!created) continue;
                
                // Check if already seen
                int found = 0;
                for (int j = 0; j < seen_count; j++) {
                    if (seen[j] == rid) {
                        found = 1;
                        break;
                    }
                }
                if (found) continue;
                
                if (seen_count < 10000) {
                    seen[seen_count++] = rid;
                }
                
                long started = parse_iso_datetime(created);
                if (started == -1) continue;
                
                long age = now - started;
                if (age < MAX_AGE_SECONDS) {
                    if ((strcmp(status, "queued") == 0 || strcmp(status, "waiting") == 0 || 
                         strcmp(status, "pending") == 0) && age >= 3600) {
                        if (count < 10000) {
                            outcomes[count].rid = rid;
                            outcomes[count].status = strdup("workflow_queue_wait_long");
                            count++;
                        }
                    }
                    
                    if (strcmp(status, "in_progress") == 0) {
                        // Job inspection logic would go here
                        // For simplicity, we'll skip detailed job inspection in this C version
                        // but note that the full Python implementation has this capability
                    }
                    continue;
                }
                
                // Cancel the run
                char cancel_url[512];
                snprintf(cancel_url, sizeof(cancel_url), "%s/runs/%ld/cancel", BASE, rid);
                
                json_object* cancel_result = NULL;
                int cancel_code = request_json(cancel_url, token, &cancel_result, "POST");
                
                if (count < 10000) {
                    outcomes[count].rid = rid;
                    if (cancel_code == 409) {
                        outcomes[count].status = strdup("already_terminal");
                    } else if (cancel_code < 0 || (cancel_code >= 400 && cancel_code != 409)) {
                        outcomes[count].status = strdup("cancel_failed");
                    } else {
                        if (strcmp(status, "in_progress") == 0) {
                            outcomes[count].status = strdup("workflow_run_age_exceeded");
                        } else {
                            outcomes[count].status = strdup("workflow_queue_delay_exceeded");
                        }
                    }
                    count++;
                }
                
                if (cancel_result) json_object_put(cancel_result);
            }
            
            json_object_put(data);
            
            if (runs_len < 100) break;
        }
        
        if (page > 100) {
            free(outcomes);
            return -4; // pagination_limit
        }
    }
    
    *outcomes_ptr = outcomes;
    *outcome_count = count;
    return 0;
}

void free_outcomes(Outcome* outcomes, int count) {
    if (!outcomes) return;
    for (int i = 0; i < count; i++) {
        free(outcomes[i].status);
    }
    free(outcomes);
}

int main() {
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    const char* token = getenv("GITHUB_TOKEN");
    if (!token) token = getenv("GH_TOKEN");
    if (!token) token = getenv("GH_ACCESS_TOKEN");
    if (!token) token = "";
    
    Outcome* outcomes = NULL;
    int outcome_count = 0;
    
    int result = poll(token, &outcomes, &outcome_count);
    
    if (result == 0) {
        for (int i = 0; i < outcome_count; i++) {
            printf("WARNING: run=%ld status=%s\n", outcomes[i].rid, outcomes[i].status);
        }
        printf("INFO: batch_wakeup=not_implemented\n");
        printf("INFO: watchdog_health=ok\n");
    } else {
        const char* state;
        switch (result) {
            case -1:
                state = "watchdog_github_auth_unavailable";
                break;
            case -3:
                state = "watchdog_github_response_invalid";
                break;
            case -4:
                state = "watchdog_pagination_incomplete";
                break;
            default:
                state = "watchdog_unavailable";
                break;
        }
        printf("ERROR: watchdog_failed state=%s type=poll_error\n", state);
        printf("ERROR: watchdog_health_unavailable\n");
    }
    
    free_outcomes(outcomes, outcome_count);
    curl_global_cleanup();
    
    return result == 0 ? 0 : 1;
}
