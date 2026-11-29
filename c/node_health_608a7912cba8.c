// abstraction-provenance: {"artifact_sha256": "6555577381501c7795612944086f82e417b98672bf53420423171b03e8bb44b2", "source_sha256": "8cb73cb9ea3a2ccee09205fcea5d8d2e1f29c369b21a3dfcf948b8029436a339", "target_language": "c"}
// node_health.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/node-health-monitor/scripts/node_health.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>
#include <unistd.h>
#include <sys/wait.h>
#include <signal.h>

#define WORKSPACE "/home/openclaw/.openclaw/workspace"
#define HEALTH_DB WORKSPACE "/db/health.db"
#define LOG_FILE WORKSPACE "/logs/node-health.log"

typedef struct {
    char id[32];
    char name[32];
    char host[64];
    char user[32];
    char ssh_key[128];
    int critical;
    int optional;
    int disk_warning;
} Node;

Node NODES[] = {
    {"node1", "Gateway", "localhost", "openclaw", "", 1, 0, 85},
    {"node2", "Worker", "100.92.155.34", "root", "~/.ssh/id_rsa", 0, 0, 85},
    {"node3", "Relay", "185.242.xxx.xxx", "root", "", 0, 0, 85},
    {"node5", "Redmi", "192.168.1.x", "openclaw", "", 0, 1, 85}
};

int NODE_COUNT = 4;

void log_message(const char* message, const char* level) {
    time_t now;
    struct tm *tm_info;
    char timestamp[26];
    
    time(&now);
    tm_info = localtime(&now);
    strftime(timestamp, 26, "%Y-%m-%d %H:%M:%S", tm_info);
    
    char entry[512];
    snprintf(entry, sizeof(entry), "[%s] [%s] %s\n", timestamp, level, message);
    printf("%s", entry);
    
    // Create log directory
    char log_dir[256];
    strcpy(log_dir, LOG_FILE);
    char* last_slash = strrchr(log_dir, '/');
    if (last_slash) {
        *last_slash = '\0';
        mkdir(log_dir, 0755);
    }
    
    FILE* f = fopen(LOG_FILE, "a");
    if (f) {
        fputs(entry, f);
        fclose(f);
    }
}

int check_ping(const char* host, int timeout) {
    char cmd[256];
    snprintf(cmd, sizeof(cmd), "ping -c 1 -W %d %s >/dev/null 2>&1", timeout, host);
    return system(cmd) == 0;
}

int check_ssh(Node* node_config) {
    char cmd[512];
    snprintf(cmd, sizeof(cmd), "ssh -o ConnectTimeout=10 -o BatchMode=yes %s@%s 'echo \"OK\"' 2>/dev/null | grep -q \"OK\"", 
             node_config->user, node_config->host);
    return system(cmd) == 0;
}

typedef struct {
    char timestamp[32];
    int available;
    float cpu;
    float ram;
    int disk;
    float load;
    char gateway_status[32];
} Metrics;

Metrics get_node_metrics(Node* node_config) {
    Metrics metrics = {0};
    metrics.available = 0;
    metrics.cpu = -1;
    metrics.ram = -1;
    metrics.disk = -1;
    metrics.load = -1;
    metrics.gateway_status[0] = '\0';
    
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(metrics.timestamp, sizeof(metrics.timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    
    char cmd[2048];
    snprintf(cmd, sizeof(cmd), 
        "ssh -o ConnectTimeout=10 %s@%s '"
        "# CPU\n"
        "echo \"CPU:$(top -bn1 | grep \\\"Cpu(s)\\\" | awk \\\"{print \\\\\\$2}\\\" | cut -d\\\"%%\\\" -f1)\"\n"
        "\n"
        "# RAM\n"
        "echo \"RAM:$(free | grep Mem | awk \\\"{print (\\\\\\$3/\\\\\\$2) * 100.0}\\\")\"\n"
        "\n"
        "# Disk\n"
        "echo \"DISK:$(df -h / | tail -1 | awk \\\"{print \\\\\\$5}\\\" | tr -d \\\"%%\\\")\"\n"
        "\n"
        "# Load\n"
        "echo \"LOAD:$(uptime | awk -F\\\"load average:\\\" \\\"{print \\\\\\$2}\\\" | awk \\\"{print \\\\\\$1}\\\" | tr -d \\\",\\\")\"\n"
        "\n"
        "# Gateway Status\n"
        "if command -v openclaw >/dev/null 2>&1; then\n"
        "    systemctl is-active openclaw-gateway 2>/dev/null || echo \\\"GATEWAY:inactive\\\"\n"
        "fi\n"
        "' 2>/dev/null", node_config->user, node_config->host);
    
    FILE* pipe = popen(cmd, "r");
    if (!pipe) {
        log_message("Failed to run SSH command", "ERROR");
        return metrics;
    }
    
    char buffer[1024];
    char output[4096] = {0};
    size_t total_len = 0;
    
    while (fgets(buffer, sizeof(buffer), pipe) != NULL && total_len < sizeof(output) - 1) {
        size_t len = strlen(buffer);
        if (total_len + len < sizeof(output)) {
            strcat(output, buffer);
            total_len += len;
        }
    }
    
    int exit_code = pclose(pipe);
    if (exit_code != 0) {
        return metrics;
    }
    
    metrics.available = 1;
    
    char* line = strtok(output, "\n");
    while (line != NULL) {
        char* colon = strchr(line, ':');
        if (colon) {
            *colon = '\0';
            char* key = line;
            char* value = colon + 1;
            
            if (strcmp(key, "CPU") == 0) {
                metrics.cpu = atof(value);
            } else if (strcmp(key, "RAM") == 0) {
                metrics.ram = atof(value);
            } else if (strcmp(key, "DISK") == 0) {
                metrics.disk = atoi(value);
            } else if (strcmp(key, "LOAD") == 0) {
                metrics.load = atof(value);
            } else if (strcmp(key, "GATEWAY") == 0) {
                strncpy(metrics.gateway_status, value, sizeof(metrics.gateway_status) - 1);
            }
        }
        line = strtok(NULL, "\n");
    }
    
    return metrics;
}

typedef struct {
    char level[16];
    char message[256];
} Alert;

Alert* check_alerts(Node* node_config, Metrics* metrics, int* alert_count) {
    Alert* alerts = malloc(10 * sizeof(Alert));
    *alert_count = 0;
    
    // Verfügbarkeit
    if (!metrics->available) {
        if (!node_config->optional) {
            strncpy(alerts[*alert_count].level, "CRITICAL", sizeof(alerts[*alert_count].level) - 1);
            snprintf(alerts[*alert_count].message, sizeof(alerts[*alert_count].message), 
                     "Node %s nicht erreichbar!", node_config->name);
            (*alert_count)++;
        }
    } else {
        // CPU
        if (metrics->cpu > 0 && metrics->cpu > 90) {
            strncpy(alerts[*alert_count].level, "WARNING", sizeof(alerts[*alert_count].level) - 1);
            snprintf(alerts[*alert_count].message, sizeof(alerts[*alert_count].message), 
                     "Node %s: CPU bei %.1f%%", node_config->name, metrics->cpu);
            (*alert_count)++;
        }
        
        // RAM
        if (metrics->ram > 0 && metrics->ram > 90) {
            strncpy(alerts[*alert_count].level, "WARNING", sizeof(alerts[*alert_count].level) - 1);
            snprintf(alerts[*alert_count].message, sizeof(alerts[*alert_count].message), 
                     "Node %s: RAM bei %.1f%%", node_config->name, metrics->ram);
            (*alert_count)++;
        }
        
        // Disk
        int disk_threshold = node_config->disk_warning;
        if (metrics->disk > 0 && metrics->disk > disk_threshold) {
            if (metrics->disk > 95) {
                strncpy(alerts[*alert_count].level, "CRITICAL", sizeof(alerts[*alert_count].level) - 1);
            } else {
                strncpy(alerts[*alert_count].level, "WARNING", sizeof(alerts[*alert_count].level) - 1);
            }
            snprintf(alerts[*alert_count].message, sizeof(alerts[*alert_count].message), 
                     "Node %s: Disk bei %d%%", node_config->name, metrics->disk);
            (*alert_count)++;
        }
        
        // Gateway
        if (node_config->critical && strcmp(metrics->gateway_status, "inactive") == 0) {
            strncpy(alerts[*alert_count].level, "CRITICAL", sizeof(alerts[*alert_count].level) - 1);
            snprintf(alerts[*alert_count].message, sizeof(alerts[*alert_count].message), 
                     "Node %s: OpenClaw Gateway nicht aktiv!", node_config->name);
            (*alert_count)++;
        }
    }
    
    return alerts;
}

void send_alert(Alert* alert) {
    char cmd[1024];
    snprintf(cmd, sizeof(cmd), 
             "python3 %s/skills/channel-status-agent/scripts/channel_status.py --type alert --message \"%s: %s\" 2>/dev/null",
             WORKSPACE, alert->level, alert->message);
    
    system(cmd);
    log_message(alert->message, "INFO");
}

Node* find_node(const char* node_id) {
    for (int i = 0; i < NODE_COUNT; i++) {
        if (strcmp(NODES[i].id, node_id) == 0) {
            return &NODES[i];
        }
    }
    return NULL;
}

int main(int argc, char* argv[]) {
    char node_arg[32] = "all";
    char check_arg[32] = "all";
    int send_alerts = 0;
    
    // Simple argument parsing
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--node") == 0 && i + 1 < argc) {
            strncpy(node_arg, argv[++i], sizeof(node_arg) - 1);
        } else if (strcmp(argv[i], "--check") == 0 && i + 1 < argc) {
            strncpy(check_arg, argv[++i], sizeof(check_arg) - 1);
        } else if (strcmp(argv[i], "--alert") == 0) {
            send_alerts = 1;
        }
    }
    
    Node* nodes_to_check[10];
    int nodes_count = 0;
    
    if (strcmp(node_arg, "all") == 0) {
        for (int i = 0; i < NODE_COUNT; i++) {
            nodes_to_check[nodes_count++] = &NODES[i];
        }
    } else {
        Node* node = find_node(node_arg);
        if (node) {
            nodes_to_check[0] = node;
            nodes_count = 1;
        } else {
            char error_msg[256];
            snprintf(error_msg, sizeof(error_msg), "Unknown node: %s", node_arg);
            log_message(error_msg, "ERROR");
            return 1;
        }
    }
    
    Alert* all_alerts = malloc(100 * sizeof(Alert));
    int total_alerts = 0;
    
    for (int i = 0; i < nodes_count; i++) {
        Node* node = nodes_to_check[i];
        char log_msg[256];
        snprintf(log_msg, sizeof(log_msg), "Checking %s (%s)", node->name, node->id);
        log_message(log_msg, "INFO");
        
        // Ping
        if (strcmp(check_arg, "ping") == 0 || strcmp(check_arg, "all") == 0) {
            if (strcmp(node->host, "localhost") != 0) {
                int ping_ok = check_ping(node->host, 5);
                log_message(ping_ok ? "  Ping: OK" : "  Ping: FAILED", "INFO");
            }
        }
        
        // SSH
        if (strcmp(check_arg, "ssh") == 0 || strcmp(check_arg, "all") == 0) {
            int ssh_ok = check_ssh(node);
            log_message(ssh_ok ? "  SSH: OK" : "  SSH: FAILED", "INFO");
        }
        
        // Metriken
        if (strcmp(check_arg, "metrics") == 0 || strcmp(check_arg, "all") == 0) {
            Metrics metrics = get_node_metrics(node);
            
            if (metrics.available) {
                char cpu_msg[64];
                if (metrics.cpu >= 0) {
                    snprintf(cpu_msg, sizeof(cpu_msg), "  CPU: %.1f%%", metrics.cpu);
                } else {
                    strcpy(cpu_msg, "  CPU: N/A");
                }
                log_message(cpu_msg, "INFO");
                
                char ram_msg[64];
                if (metrics.ram >= 0) {
                    snprintf(ram_msg, sizeof(ram_msg), "  RAM: %.1f%%", metrics.ram);
                } else {
                    strcpy(ram_msg, "  RAM: N/A");
                }
                log_message(ram_msg, "INFO");
                
                char disk_msg[64];
                if (metrics.disk >= 0) {
                    snprintf(disk_msg, sizeof(disk_msg), "  Disk: %d%%", metrics.disk);
                } else {
                    strcpy(disk_msg, "  Disk: N/A");
                }
                log_message(disk_msg, "INFO");
                
                char load_msg[64];
                if (metrics.load >= 0) {
                    snprintf(load_msg, sizeof(load_msg), "  Load: %.2f", metrics.load);
                } else {
                    strcpy(load_msg, "  Load: N/A");
                }
                log_message(load_msg, "INFO");
            } else {
                log_message("  Metrics: UNAVAILABLE", "INFO");
            }
            
            // Alerts prüfen
            int alert_count;
            Alert* alerts = check_alerts(node, &metrics, &alert_count);
            for (int j = 0; j < alert_count; j++) {
                all_alerts[total_alerts++] = alerts[j];
            }
            free(alerts);
        }
    }
    
    // Alerts senden
    if (send_alerts && total_alerts > 0) {
        char alert_msg[64];
        snprintf(alert_msg, sizeof(alert_msg), "\nSending %d alerts...", total_alerts);
        log_message(alert_msg, "INFO");
        
        for (int i = 0; i < total_alerts; i++) {
            send_alert(&all_alerts[i]);
        }
    } else if (total_alerts > 0) {
        char alert_msg[128];
        snprintf(alert_msg, sizeof(alert_msg), "\n%d alerts found (use --alert to send)", total_alerts);
        log_message(alert_msg, "INFO");
    } else {
        log_message("\nAll nodes healthy!", "INFO");
    }
    
    free(all_alerts);
    return 0;
}
