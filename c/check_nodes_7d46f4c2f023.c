// abstraction-provenance: {"artifact_sha256": "cdf1bc6da66fdacb0567a2011c2bf4d858c1a1a98a8587cd75bb2492393943c0", "source_sha256": "5a841c728d9c1585b5c3191e88fdd38cf887a0d51560ce803b8c0172412bef3d", "target_language": "c"}
// check_nodes.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/multi-nodes-utils/scripts/check_nodes.py
// auch in: OpenClaw@gateway2:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/wait.h>
#include <unistd.h>
#include <errno.h>

#define MAX_NODES 10
#define MAX_OUTPUT_LEN 1024

typedef struct {
    char id[32];
    int always_available;
    char capacity[32];
    int priority;
    char description[256];
} NodeConfig;

typedef struct {
    char id[32];
    int online;
    int available;
    char response[MAX_OUTPUT_LEN];
} NodeStatus;

// Node-Konfiguration
NodeConfig NODES[] = {
    {"node1", 1, "medium", 2, "Gateway-Master"},
    {"node2", 1, "medium", 3, "Stable Worker"},
    {"node3", 0, "medium", 4, "Bald verfuegbar (nach Reorganisation)"},
    {"node5", 0, "low", 5, "Mobile (bei Internet verfuegbar)"},
    {"node7", 1, "high", 1, "Docker Hauptarbeitspferd (bald verfuegbar)"}
};
int NODE_COUNT = 5;

void get_current_time(char* buffer, size_t size) {
    time_t now = time(NULL);
    struct tm* local = localtime(&now);
    strftime(buffer, size, "%Y-%m-%d %H:%M:%S", local);
}

int execute_command(const char* cmd, char* output, size_t output_size) {
    FILE* fp;
    int status = -1;
    
    // Setze Timeout mit alarm (Unix-spezifisch)
    // Alternative: fork/exec mit select/poll fuer bessere Kontrolle
    
    fp = popen(cmd, "r");
    if (fp == NULL) {
        snprintf(output, output_size, "Failed to run command");
        return -1;
    }
    
    if (fgets(output, output_size, fp) != NULL) {
        // Entferne Zeilenumbruch
        char* pos;
        if ((pos = strchr(output, '\n')) != NULL) {
            *pos = '\0';
        }
    } else {
        strcpy(output, "");
    }
    
    status = pclose(fp);
    return WEXITSTATUS(status);
}

NodeStatus check_node_status(const char* node_id) {
    NodeStatus status;
    strncpy(status.id, node_id, sizeof(status.id) - 1);
    status.id[sizeof(status.id) - 1] = '\0';
    
    char cmd[256];
    snprintf(cmd, sizeof(cmd), "timeout 5 openclaw nodes status %s", node_id);
    
    char output[MAX_OUTPUT_LEN];
    int result = execute_command(cmd, output, sizeof(output));
    
    // Konvertiere Output zu Kleinbuchstaben fuer Vergleich
    char lower_output[MAX_OUTPUT_LEN];
    strncpy(lower_output, output, sizeof(lower_output) - 1);
    lower_output[sizeof(lower_output) - 1] = '\0';
    
    for (int i = 0; lower_output[i]; i++) {
        lower_output[i] = tolower(lower_output[i]);
    }
    
    status.online = (result == 0) && 
                   (strstr(lower_output, "online") || strstr(lower_output, "active"));
    
    // Finde Konfiguration fuer diesen Node
    status.available = 0;
    for (int i = 0; i < NODE_COUNT; i++) {
        if (strcmp(NODES[i].id, node_id) == 0) {
            status.available = NODES[i].always_available;
            break;
        }
    }
    
    if (strlen(output) > 100) {
        strncpy(status.response, output, 100);
        status.response[100] = '\0';
    } else {
        strncpy(status.response, output, sizeof(status.response) - 1);
        status.response[sizeof(status.response) - 1] = '\0';
    }
    
    if (strlen(status.response) == 0) {
        strcpy(status.response, "No response");
    }
    
    return status;
}

void print_table(NodeStatus* nodes_status, int count) {
    printf("\n%s\n", "==========================================================================================");
    printf("%-8s %-12s %-12s %-10s %-10s %s\n", "Node", "Status", "Verfuegbar", "Kapazitaet", "Prioritaet", "Geraet/Beschreibung");
    printf("%s\n", "==========================================================================================");
    
    for (int i = 0; i < count; i++) {
        NodeStatus* status = &nodes_status[i];
        NodeConfig* config = NULL;
        
        // Finde Konfiguration
        for (int j = 0; j < NODE_COUNT; j++) {
            if (strcmp(NODES[j].id, status->id) == 0) {
                config = &NODES[j];
                break;
            }
        }
        
        const char* status_icon = status->online ? "🟢 Online" : "🔴 Offline";
        const char* avail_icon = status->available ? "✅ Immer" : "📱 Bedingt";
        const char* capacity = config ? config->capacity : "unknown";
        char priority_str[16];
        snprintf(priority_str, sizeof(priority_str), "%d", config ? config->priority : 0);
        const char* device = config ? config->description : "";
        
        printf("%-8s %-12s %-12s %-10s %-10s %s\n", 
               status->id, status_icon, avail_icon, capacity, 
               config ? priority_str : "-", device);
    }
    
    printf("%s\n", "==========================================================================================");
    
    char timestamp[64];
    get_current_time(timestamp, sizeof(timestamp));
    printf("\nGeprueft am: %s\n", timestamp);
}

void print_json(NodeStatus* nodes_status, int count) {
    char timestamp[64];
    time_t now = time(NULL);
    struct tm* utc_tm = gmtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%SZ", utc_tm);
    
    printf("{\n");
    printf("  \"timestamp\": \"%s\",\n", timestamp);
    printf("  \"nodes\": {\n");
    
    for (int i = 0; i < count; i++) {
        NodeStatus* status = &nodes_status[i];
        NodeConfig* config = NULL;
        
        // Finde Konfiguration
        for (int j = 0; j < NODE_COUNT; j++) {
            if (strcmp(NODES[j].id, status->id) == 0) {
                config = &NODES[j];
                break;
            }
        }
        
        printf("    \"%s\": {\n", status->id);
        printf("      \"status\": {\n");
        printf("        \"id\": \"%s\",\n", status->id);
        printf("        \"online\": %s,\n", status->online ? "true" : "false");
        printf("        \"available\": %s,\n", status->available ? "true" : "false");
        printf("        \"response\": \"%s\"\n", status->response);
        printf("      },\n");
        printf("      \"config\": {\n");
        if (config) {
            printf("        \"always_available\": %s,\n", config->always_available ? "true" : "false");
            printf("        \"capacity\": \"%s\",\n", config->capacity);
            printf("        \"priority\": %d,\n", config->priority);
            printf("        \"description\": \"%s\"\n", config->description);
        }
        printf("      }\n");
        printf("    }%s\n", (i < count - 1) ? "," : "");
    }
    
    printf("  }\n");
    printf("}\n");
}

int save_to_file(const char* filename, NodeStatus* nodes_status, int count) {
    FILE* f = fopen(filename, "w");
    if (!f) {
        return -1;
    }
    
    char timestamp[64];
    time_t now = time(NULL);
    struct tm* utc_tm = gmtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%SZ", utc_tm);
    
    fprintf(f, "{\n");
    fprintf(f, "  \"timestamp\": \"%s\",\n", timestamp);
    fprintf(f, "  \"nodes\": {\n");
    
    for (int i = 0; i < count; i++) {
        NodeStatus* status = &nodes_status[i];
        fprintf(f, "    \"%s\": {\n", status->id);
        fprintf(f, "      \"id\": \"%s\",\n", status->id);
        fprintf(f, "      \"online\": %s,\n", status->online ? "true" : "false");
        fprintf(f, "      \"available\": %s,\n", status->available ? "true" : "false");
        fprintf(f, "      \"response\": \"%s\"\n", status->response);
        fprintf(f, "    }%s\n", (i < count - 1) ? "," : "");
    }
    
    fprintf(f, "  }\n");
    fprintf(f, "}\n");
    
    fclose(f);
    return 0;
}

int main(int argc, char* argv[]) {
    int format_table = 1;  // Standard ist Tabelle
    char save_file[256] = "";
    
    // Einfache Argumentverarbeitung
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--format") == 0 || strcmp(argv[i], "-f") == 0) {
            if (i + 1 < argc) {
                if (strcmp(argv[i+1], "json") == 0) {
                    format_table = 0;
                }
                i++;
            }
        } else if (strcmp(argv[i], "--save") == 0 || strcmp(argv[i], "-s") == 0) {
            if (i + 1 < argc) {
                strncpy(save_file, argv[i+1], sizeof(save_file) - 1);
                save_file[sizeof(save_file) - 1] = '\0';
                i++;
            }
        }
    }
    
    printf("🔍 Pruefe Node-Status...\n");
    
    // Pruefe alle Nodes
    NodeStatus nodes_status[MAX_NODES];
    int node_count = 0;
    
    for (int i = 0; i < NODE_COUNT && node_count < MAX_NODES; i++) {
        printf("  → %s... ", NODES[i].id);
        fflush(stdout);
        
        nodes_status[node_count] = check_node_status(NODES[i].id);
        printf("%s\n", nodes_status[node_count].online ? "✓" : "✗");
        node_count++;
    }
    
    // Ausgabe
    if (format_table) {
        print_table(nodes_status, node_count);
    } else {
        print_json(nodes_status, node_count);
    }
    
    // Speichern
    if (strlen(save_file) > 0) {
        if (save_to_file(save_file, nodes_status, node_count) == 0) {
            printf("\n💾 Gespeichert: %s\n", save_file);
        } else {
            printf("\n❌ Fehler beim Speichern: %s\n", save_file);
        }
    }
    
    // Zusammenfassung
    int online_count = 0;
    for (int i = 0; i < node_count; i++) {
        if (nodes_status[i].online) {
            online_count++;
        }
    }
    printf("\n📊 Zusammenfassung: %d/%d Nodes online\n", online_count, node_count);
    
    return 0;
}
