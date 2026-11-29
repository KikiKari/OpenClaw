// abstraction-provenance: {"artifact_sha256": "d2617319a21dd2e42ae5a58b6ce807387b8edf33e53b35f2429c772cec4015d3", "source_sha256": "128b137e5c7d86f81ea7fdb61718540c70e4ed38de4430ae6a23a5739962c024", "target_language": "c"}
// dispatch_job.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>

/*
Job Dispatcher - Verteilt Jobs auf passende Nodes
*/

// Node-Konfiguration
typedef struct {
    const char* id;
    int always_available;
    const char* capacity;
    int priority;
    const char* device;
} Node;

Node NODES[] = {
    {"node1", 1, "medium", 2, NULL},
    {"node2", 1, "medium", 3, NULL},
    {"node3", 0, "medium", 4, NULL},
    {"node5", 0, "low", 5, "Redmi Note 11S"},
    {"node7", 1, "high", 1, NULL}
};

#define NUM_NODES (sizeof(NODES) / sizeof(Node))

const char* get_job_weight(const char* script_path, int target_langs_count) {
    /* Bewertet Job-Gewicht */
    struct stat st;
    if (stat(script_path, &st) != 0) {
        return "medium";
    }
    
    long script_size = st.st_size;
    long total_work = script_size * target_langs_count;
    
    if (total_work > 50000) {  // > 50KB
        return "heavy";
    } else if (total_work > 10000) {  // > 10KB
        return "medium";
    } else {
        return "light";
    }
}

int check_mobile_online() {
    /* Prüft ob Redmi (Node 5) Internet hat */
    pid_t pid = fork();
    if (pid == 0) {
        execlp("openclaw", "openclaw", "nodes", "status", "node5", NULL);
        exit(1);
    } else if (pid > 0) {
        int status;
        waitpid(pid, &status, 0);
        return WIFEXITED(status) && WEXITSTATUS(status) == 0;
    }
    return 0;
}

int check_node_available(const char* node_id) {
    /* Prüft ob Node erreichbar ist */
    Node* node = NULL;
    for (int i = 0; i < NUM_NODES; i++) {
        if (strcmp(NODES[i].id, node_id) == 0) {
            node = &NODES[i];
            break;
        }
    }
    
    if (!node) {
        return 0;
    }
    
    // Nicht immer-verfügbare Nodes nur wenn explizit requested
    if (!node->always_available) {
        // Für light-jobs prüfen wir ob online
        if (strcmp(node_id, "node5") == 0) {  // Redmi
            return check_mobile_online();
        }
        return 0;
    }
    
    // Für immer-verfügbare Nodes: prüfe ob wirklich online
    pid_t pid = fork();
    if (pid == 0) {
        execlp("openclaw", "openclaw", "nodes", "status", node_id, NULL);
        exit(1);
    } else if (pid > 0) {
        int status;
        waitpid(pid, &status, 0);
        return WIFEXITED(status) && WEXITSTATUS(status) == 0;
    }
    return node->always_available;
}

const char* select_node(const char* job_weight) {
    /* Wählt besten Node basierend auf Job-Gewicht */
    const char** preferred = NULL;
    int preferred_count = 0;
    
    if (strcmp(job_weight, "heavy") == 0) {
        // Schwere Jobs → Node 7 (Docker), dann Node 2, dann Node 1
        static const char* heavy_preferred[] = {"node7", "node2", "node1"};
        preferred = heavy_preferred;
        preferred_count = 3;
    } else if (strcmp(job_weight, "medium") == 0) {
        // Mittlere Jobs → Stable Nodes
        static const char* medium_preferred[] = {"node2", "node1", "node7"};
        preferred = medium_preferred;
        preferred_count = 3;
    } else {  // light
        // Leichte Jobs → Mobile/verfügbare Nodes
        static const char* light_preferred[] = {"node5", "node1", "node2"};
        preferred = light_preferred;
        preferred_count = 3;
    }
    
    // Prüfe Verfügbarkeit
    for (int i = 0; i < preferred_count; i++) {
        if (check_node_available(preferred[i])) {
            return preferred[i];
        }
    }
    
    // Fallback
    return "node1";
}

void dispatch(const char* job_script, char** target_langs, int langs_count, 
               char* result_job, char* result_weight, char* result_selected_node, 
               char* result_target_langs, char* result_status) {
    /* Dispatched Job und gibt Info zurück */
    strcpy(result_job, job_script);
    
    // Build target langs string
    result_target_langs[0] = '\0';
    for (int i = 0; i < langs_count; i++) {
        strcat(result_target_langs, target_langs[i]);
        if (i < langs_count - 1) strcat(result_target_langs, ",");
    }
    
    strcpy(result_weight, get_job_weight(job_script, langs_count));
    strcpy(result_selected_node, select_node(result_weight));
    strcpy(result_status, "dispatched");
}

void print_usage(const char* prog_name) {
    printf("Usage: %s --job JOB_FILE [--langs LANGS] [--weight WEIGHT] [--execute]\n", prog_name);
    printf("       %s -j JOB_FILE [-l LANGS] [-w WEIGHT] [-x]\n", prog_name);
    printf("\nOptions:\n");
    printf("  -j, --job JOB_FILE     Path to job script\n");
    printf("  -l, --langs LANGS      Comma-separated target languages (default: perl5)\n");
    printf("  -w, --weight WEIGHT    Force job weight (light|medium|heavy)\n");
    printf("  -x, --execute          Actually execute on selected node\n");
}

int main(int argc, char* argv[]) {
    const char* job_path = NULL;
    char langs_str[1024] = "perl5";
    const char* weight_override = NULL;
    int execute_flag = 0;
    
    // Simple argument parsing
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--job") == 0 || strcmp(argv[i], "-j") == 0) {
            if (i + 1 < argc) {
                job_path = argv[++i];
            } else {
                fprintf(stderr, "Error: --job requires an argument\n");
                print_usage(argv[0]);
                return 1;
            }
        } else if (strcmp(argv[i], "--langs") == 0 || strcmp(argv[i], "-l") == 0) {
            if (i + 1 < argc) {
                strncpy(langs_str, argv[++i], sizeof(langs_str) - 1);
                langs_str[sizeof(langs_str) - 1] = '\0';
            }
        } else if (strcmp(argv[i], "--weight") == 0 || strcmp(argv[i], "-w") == 0) {
            if (i + 1 < argc) {
                weight_override = argv[++i];
            } else {
                fprintf(stderr, "Error: --weight requires an argument\n");
                print_usage(argv[0]);
                return 1;
            }
        } else if (strcmp(argv[i], "--execute") == 0 || strcmp(argv[i], "-x") == 0) {
            execute_flag = 1;
        } else if (strcmp(argv[i], "--help") == 0 || strcmp(argv[i], "-h") == 0) {
            print_usage(argv[0]);
            return 0;
        } else {
            fprintf(stderr, "Unknown option: %s\n", argv[i]);
            print_usage(argv[0]);
            return 1;
        }
    }
    
    if (!job_path) {
        fprintf(stderr, "❌ Job path is required\n");
        print_usage(argv[0]);
        return 1;
    }
    
    // Check if job exists
    if (access(job_path, F_OK) != 0) {
        fprintf(stderr, "❌ Job not found: %s\n", job_path);
        return 1;
    }
    
    // Parse target languages
    char* target_langs[32];
    int langs_count = 0;
    char* token = strtok(langs_str, ",");
    while (token && langs_count < 32) {
        target_langs[langs_count++] = token;
        token = strtok(NULL, ",");
    }
    
    // Determine weight
    const char* weight;
    char weight_buf[32];
    if (weight_override) {
        weight = weight_override;
    } else {
        weight = get_job_weight(job_path, langs_count);
    }
    strcpy(weight_buf, weight);
    
    // Select node
    const char* selected_node = select_node(weight_buf);
    
    // Get file size
    struct stat st;
    stat(job_path, &st);
    long file_size = st.st_size;
    
    // Output
    printf("📦 Job Dispatch Information\n");
    printf("==================================================\n");
    printf("Job: %s\n", job_path);
    printf("Size: %ld bytes\n", file_size);
    printf("Target langs: ");
    for (int i = 0; i < langs_count; i++) {
        printf("%s", target_langs[i]);
        if (i < langs_count - 1) printf(",");
    }
    printf("\n");
    printf("Job weight: %s\n", weight_buf);
    printf("Selected node: %s\n", selected_node);
    printf("==================================================\n");
    
    if (execute_flag) {
        printf("\n🚀 Executing on %s...\n", selected_node);
        // TODO: Implement remote execution
        printf("(Remote execution not yet implemented)\n");
    } else {
        printf("\n💡 To execute: %s --job %s --execute\n", argv[0], job_path);
    }
    
    return 0;
}
