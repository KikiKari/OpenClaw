// abstraction-provenance: {"artifact_sha256": "6a238e785de9e27ce0177cbb5203376b321f1380d3a04b260d377e3990e16e81", "source_sha256": "748c0fc07a58caf07d4983d358cf0e1ce57c4e180b87ae617d598f53c61efcec", "target_language": "c"}
// dispatch_job.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <uuid/uuid.h>
#include <json-c/json.h>

#define MAX_NODES 10
#define MAX_LANGS 20
#define MAX_BUFFER 4096

typedef struct {
    char id[50];
    int always_available;
    char capacity[20];
    int priority;
    char description[100];
    char device[100];
} Node;

typedef struct {
    char node_id[50];
    char names[10][100];
    int name_count;
} NodeNames;

Node nodes[] = {
    {"node1", 1, "medium", 3, "Gateway", ""},
    {"node2", 0, "high", 1, "ARM Server", ""},
    {"node3", 0, "medium", 4, "AMD Server", ""},
    {"node4", 0, "low", 5, "", "Redmi Note 11S"},
    {"node5", 0, "high", 2, "", "Lenovo"},
    {"node6", 0, "", 0, "", "Lenovo (Docker)"}
};

NodeNames node_names[] = {
    {"node2", {{"openclaw-node2"}, {"arm64-node"}, {"v2202604104722449961"}, {"v2202604104722449961.taild25fea.ts.net"}, {"100.82.198.122"}}, 5},
    {"node3", {{"openclaw-node3"}, {"openclaw-node3.taild25fea.ts.net"}, {"100.73.154.125"}}, 3},
    {"node4", {{"openclaw-node4"}, {"redmi-note-11s"}, {"redmi-note-11s.taild25fea.ts.net"}, {"100.94.134.39"}}, 4},
    {"node5", {{"openclaw-node5"}, {"windows node (lenovo-7)"}}, 2},
    {"node6", {{"openclaw-node6"}}, 1}
};

int job_weight_bytes(const char* script_path, int target_langs_count) {
    struct stat st;
    if (stat(script_path, &st) == 0) {
        return st.st_size * target_langs_count;
    }
    return 0;
}

const char* get_job_weight(const char* script_path, int target_langs_count) {
    if (access(script_path, F_OK) != 0) {
        return "medium";
    }
    
    int total_work = job_weight_bytes(script_path, target_langs_count);
    
    if (total_work > 50000) {
        return "heavy";
    } else if (total_work > 10000) {
        return "medium";
    } else {
        return "light";
    }
}

char* run_command(const char* cmd) {
    static char buffer[MAX_BUFFER];
    FILE* pipe = popen(cmd, "r");
    if (!pipe) return NULL;
    
    memset(buffer, 0, sizeof(buffer));
    fread(buffer, 1, sizeof(buffer)-1, pipe);
    pclose(pipe);
    return buffer;
}

json_object* fetch_node_status() {
    char* output = run_command("openclaw nodes status --json");
    if (!output) return NULL;
    
    json_object* root = json_tokener_parse(output);
    if (!root) return NULL;
    
    json_object* nodes_array;
    if (!json_object_object_get_ex(root, "nodes", &nodes_array)) {
        json_object_put(root);
        return NULL;
    }
    
    return root;
}

int is_node_connected(json_object* status, const char* node_id) {
    if (!status) return 0;
    
    json_object* nodes_array;
    if (!json_object_object_get_ex(status, "nodes", &nodes_array)) {
        return 0;
    }
    
    int array_length = json_object_array_length(nodes_array);
    
    for (int i = 0; i < array_length; i++) {
        json_object* item = json_object_array_get_idx(nodes_array, i);
        if (!item) continue;
        
        json_object* connected_obj;
        json_bool connected = 0;
        if (json_object_object_get_ex(item, "connected", &connected_obj)) {
            connected = json_object_get_boolean(connected_obj);
        }
        
        if (connected) {
            // Check if this item matches our node
            for (int j = 0; j < sizeof(node_names)/sizeof(NodeNames); j++) {
                if (strcmp(node_names[j].node_id, node_id) == 0) {
                    // Check names match
                    json_object* display_name_obj;
                    json_object* node_id_obj;
                    json_object* remote_ip_obj;
                    
                    char display_name[100] = "";
                    char node_id_str[100] = "";
                    char remote_ip[100] = "";
                    
                    if (json_object_object_get_ex(item, "displayName", &display_name_obj)) {
                        strncpy(display_name, json_object_get_string(display_name_obj), sizeof(display_name)-1);
                    }
                    if (json_object_object_get_ex(item, "nodeId", &node_id_obj)) {
                        strncpy(node_id_str, json_object_get_string(node_id_obj), sizeof(node_id_str)-1);
                    }
                    if (json_object_object_get_ex(item, "remoteIp", &remote_ip_obj)) {
                        strncpy(remote_ip, json_object_get_string(remote_ip_obj), sizeof(remote_ip)-1);
                    }
                    
                    // Compare with node names
                    for (int k = 0; k < node_names[j].name_count; k++) {
                        if (strstr(display_name, node_names[j].names[k]) ||
                            strstr(node_id_str, node_names[j].names[k]) ||
                            strstr(remote_ip, node_names[j].names[k])) {
                            return 1;
                        }
                    }
                }
            }
        }
    }
    
    if (strcmp(node_id, "node1") == 0) {
        return 1; // Gateway always available if status request succeeded
    }
    
    return 0;
}

const char* select_node(const char* job_weight, json_object* status) {
    static const char* heavy_preferred[] = {"node1", "node2", "node5", "node6", NULL};
    static const char* medium_preferred[] = {"node1", "node2", "node3", "node6", NULL};
    static const char* light_preferred[] = {"node2", "node1", "node3", "node4", NULL};
    
    const char** preferred = NULL;
    
    if (strcmp(job_weight, "heavy") == 0) {
        preferred = heavy_preferred;
    } else if (strcmp(job_weight, "medium") == 0) {
        preferred = medium_preferred;
    } else if (strcmp(job_weight, "light") == 0) {
        preferred = light_preferred;
    } else {
        return NULL;
    }
    
    for (int i = 0; preferred[i] != NULL; i++) {
        if (is_node_connected(status, preferred[i])) {
            return preferred[i];
        }
    }
    
    return NULL;
}

void generate_uuid(char* uuid_str) {
    uuid_t uuid;
    uuid_generate(uuid);
    uuid_unparse(uuid, uuid_str);
}

char* execute_translation(json_object* job, void (*transport)(json_object*)) {
    // This would need to be implemented based on your transport mechanism
    fprintf(stderr, "Translation execution not fully implemented in C version\n");
    return strdup("// Translated code placeholder");
}

json_object* dispatch(const char* job_script, char target_langs[][50], int lang_count,
                     const char* source_text, const char* source_language) {
    json_object* result = json_object_new_object();
    json_object* translation_jobs = json_object_new_array();
    
    const char* weight = get_job_weight(job_script, lang_count);
    json_object* status_obj = fetch_node_status();
    const char* selected_node = select_node(weight, status_obj);
    
    json_object_object_add(result, "job", json_object_new_string(job_script));
    json_object_object_add(result, "weight", json_object_new_string(weight));
    json_object_object_add(result, "selected_node", 
                          selected_node ? json_object_new_string(selected_node) : NULL);
    
    json_object* langs_array = json_object_new_array();
    for (int i = 0; i < lang_count; i++) {
        json_object_array_add(langs_array, json_object_new_string(target_langs[i]));
    }
    json_object_object_add(result, "target_langs", langs_array);
    
    for (int i = 0; i < lang_count; i++) {
        json_object* job = json_object_new_object();
        
        char uuid_str[37];
        generate_uuid(uuid_str);
        
        json_object_object_add(job, "job_id", json_object_new_string(uuid_str));
        json_object_object_add(job, "source", json_object_new_string(job_script));
        json_object_object_add(job, "target_language", json_object_new_string(target_langs[i]));
        json_object_object_add(job, "selected_node", 
                              selected_node ? json_object_new_string(selected_node) : NULL);
        
        if (source_text) {
            json_object_object_add(job, "source_text", json_object_new_string(source_text));
        }
        if (source_language) {
            json_object_object_add(job, "source_language", json_object_new_string(source_language));
        }
        
        json_object_array_add(translation_jobs, job);
    }
    
    json_object_object_add(result, "translation_jobs", translation_jobs);
    json_object_object_add(result, "status", 
                          selected_node ? json_object_new_string("selected") : json_object_new_string("unavailable"));
    
    if (status_obj) json_object_put(status_obj);
    
    return result;
}

int main(int argc, char* argv[]) {
    if (argc < 3) {
        fprintf(stderr, "Usage: %s --job <job_script> [--langs <languages>] [--weight <weight>] [--execute]\n", argv[0]);
        return 1;
    }
    
    char job_path[256] = "";
    char target_langs_str[256] = "perl5";
    char weight_forced[20] = "";
    int execute_flag = 0;
    
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--job") == 0 || strcmp(argv[i], "-j") == 0) {
            if (i + 1 < argc) {
                strncpy(job_path, argv[++i], sizeof(job_path) - 1);
            }
        } else if (strcmp(argv[i], "--langs") == 0 || strcmp(argv[i], "-l") == 0) {
            if (i + 1 < argc) {
                strncpy(target_langs_str, argv[++i], sizeof(target_langs_str) - 1);
            }
        } else if (strcmp(argv[i], "--weight") == 0 || strcmp(argv[i], "-w") == 0) {
            if (i + 1 < argc) {
                strncpy(weight_forced, argv[++i], sizeof(weight_forced) - 1);
            }
        } else if (strcmp(argv[i], "--execute") == 0 || strcmp(argv[i], "-x") == 0) {
            execute_flag = 1;
        }
    }
    
    if (strlen(job_path) == 0) {
        fprintf(stderr, "❌ Job path is required\n");
        return 1;
    }
    
    if (access(job_path, F_OK) != 0) {
        fprintf(stderr, "❌ Job not found: %s\n", job_path);
        return 1;
    }
    
    // Parse target languages
    char target_langs[MAX_LANGS][50];
    int lang_count = 0;
    
    char* token = strtok(target_langs_str, ",");
    while (token && lang_count < MAX_LANGS) {
        strncpy(target_langs[lang_count], token, sizeof(target_langs[lang_count]) - 1);
        target_langs[lang_count][sizeof(target_langs[lang_count]) - 1] = '\0';
        lang_count++;
        token = strtok(NULL, ",");
    }
    
    if (lang_count == 0) {
        strcpy(target_langs[0], "perl5");
        lang_count = 1;
    }
    
    // Determine weight
    const char* weight;
    if (strlen(weight_forced) > 0) {
        weight = weight_forced;
    } else {
        weight = get_job_weight(job_path, lang_count);
    }
    
    // Select node
    json_object* status = fetch_node_status();
    const char* selected_node = select_node(weight, status);
    
    // Output information
    printf("📦 Job Dispatch Information\n");
    printf("==================================================\n");
    printf("Job: %s\n", job_path);
    
    struct stat st;
    if (stat(job_path, &st) == 0) {
        printf("Size: %ld bytes\n", st.st_size);
    }
    
    printf("Target langs: ");
    for (int i = 0; i < lang_count; i++) {
        printf("%s%s", target_langs[i], (i < lang_count - 1) ? ", " : "");
    }
    printf("\n");
    
    printf("Job weight: %s\n", weight);
    printf("Selected node: %s\n", selected_node ? selected_node : "NULL");
    printf("==================================================\n");
    
    if (execute_flag) {
        printf("\nTranslation dispatch on %s is not implemented.\n", 
               selected_node ? selected_node : "unknown");
        return 1;
    } else {
        printf("\n💡 To execute: %s --job %s --execute\n", argv[0], job_path);
    }
    
    if (status) json_object_put(status);
    return 0;
}
