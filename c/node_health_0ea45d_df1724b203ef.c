// abstraction-provenance: {"artifact_sha256": "12137547c262895c22ed1587f24fe74ecfc4eeac81dca236be7807e81491a3f6", "source_sha256": "0ea45de4496e55f73aa9b10188cc6a04921d74e1cadbe0ac04a948d0f2772243", "target_language": "c"}
// node_health.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:skills/node-health-monitor/scripts/node_health.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <dirent.h>
#include <libgen.h>

#define MAX_PATH 1024
#define MAX_LINE 4096
#define MAX_NODES 10

// Konfiguration
char WORKSPACE[MAX_PATH] = "/home/openclaw/.openclaw/workspace";
char HEALTH_DB[MAX_PATH];
char LOG_FILE[MAX_PATH];

// Node Struktur
typedef struct {
    char id[32];
    char name[64];
    char host[64];
    char user[32];
    char ssh_key[256];
    char ssh_opts[256];
    int port;
    int critical;
    int optional;
    int disk_warning;
} Node;

Node NODES[MAX_NODES];
int node_count = 0;

void init_paths() {
    snprintf(HEALTH_DB, sizeof(HEALTH_DB), "%s/db/health.db", WORKSPACE);
    snprintf(LOG_FILE, sizeof(LOG_FILE), "%s/logs/node-health.log", WORKSPACE);
}

void log_message(const char* message, const char* level) {
    time_t now;
    struct tm *tm_info;
    char timestamp[64];
    
    time(&now);
    tm_info = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", tm_info);
    
    char entry[4096];
    snprintf(entry, sizeof(entry), "[%s] [%s] %s\n", timestamp, level, message);
    printf("%s", entry);
    
    // Log-Datei erstellen
    char log_dir[MAX_PATH];
    strcpy(log_dir, LOG_FILE);
    dirname(log_dir);
    
    // Verzeichnisstruktur erstellen
    char cmd[1024];
    snprintf(cmd, sizeof(cmd), "mkdir -p \"%s\" 2>/dev/null", log_dir);
    system(cmd);
    
    FILE* f = fopen(LOG_FILE, "a");
    if (f) {
        fprintf(f, "%s", entry);
        fclose(f);
    }
}

int check_ping(const char* host, int timeout) {
    char cmd[256];
    snprintf(cmd, sizeof(cmd), "ping -c 1 -W %d %s >/dev/null 2>&1", timeout, host);
    return system(cmd) == 0;
}

int check_ssh(Node* node_config) {
    char cmd[1024];
    char opts[512] = "";
    
    if (strlen(node_config->ssh_opts) > 0) {
        strcat(opts, node_config->ssh_opts);
        strcat(opts, " ");
    }
    
    if (node_config->port > 0) {
        char port_str[32];
        snprintf(port_str, sizeof(port_str), "-p %d ", node_config->port);
        strcat(opts, port_str);
    }
    
    snprintf(cmd, sizeof(cmd), "ssh %s-o ConnectTimeout=10 -o BatchMode=yes %s@%s echo \"OK\" 2>/dev/null | grep -q \"OK\"",
             opts, node_config->user, node_config->host);
    
    return system(cmd) == 0;
}

typedef struct {
    char timestamp[64];
    int available;
    float cpu;
    float ram;
    int disk;
    float load;
    char gateway_status[32];
    int has_cpu;
    int has_ram;
    int has_disk;
    int has_load;
    int has_gateway;
} Metrics;

Metrics get_node_metrics(Node* node_config) {
    Metrics metrics = {0};
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(metrics.timestamp, sizeof(metrics.timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    
    char cmd[4096];
    snprintf(cmd, sizeof(cmd), 
        "ssh -o ConnectTimeout=10 %s@%s '"
        "# CPU\n"
        "echo \"CPU:$(top -bn1 | grep \"Cpu(s)\" | awk \"{print \\$2}\" | cut -d%% -f1)\"\n"
        "\n"
        "# RAM\n"
        "echo \"RAM:$(free | grep Mem | awk \"{print (\\$3/\\$2) * 100.0}\")\"\n"
        "\n"
        "# Disk\n"
        "echo \"DISK:$(df -h / | tail -1 | awk \"{print \\$5}\" | tr -d %%\")\"\n"
        "\n"
        "# Load\n"
        "echo \"LOAD:$(uptime | awk -F\"load average:\" \"{print \\$2}\" | awk \"{print \\$1}\" | tr -d ,)\"\n"
        "\n"
        "# Gateway Status\n"
        "if command -v openclaw >/dev/null 2>&1; then\n"
        "    systemctl is-active openclaw-gateway 2>/dev/null || echo \"GATEWAY:inactive\"\n"
        "fi\n"
        "' 2>/dev/null", node_config->user, node_config->host);
    
    FILE* pipe = popen(cmd, "r");
    if (pipe) {
        char line[512];
        metrics.available = 1;
        
        while (fgets(line, sizeof(line), pipe)) {
            line[strcspn(line, "\n")] = 0; // Remove newline
            
            if (strstr(line, "CPU:") == line) {
                metrics.cpu = atof(line + 4);
                metrics.has_cpu = 1;
            } else if (strstr(line, "RAM:") == line) {
                metrics.ram = atof(line + 4);
                metrics.has_ram = 1;
            } else if (strstr(line, "DISK:") == line) {
                metrics.disk = atoi(line + 5);
                metrics.has_disk = 1;
            } else if (strstr(line, "LOAD:") == line) {
                metrics.load = atof(line + 5);
                metrics.has_load = 1;
            } else if (strstr(line, "GATEWAY:") == line) {
                strncpy(metrics.gateway_status, line + 9, sizeof(metrics.gateway_status) - 1);
                metrics.has_gateway = 1;
            }
        }
        pclose(pipe);
    }
    
    return metrics;
}

typedef struct {
    char level[16];
    char message[512];
} Alert;

int check_alerts(Node* node_config, Metrics* metrics, Alert* alerts) {
    int alert_count = 0;
    
    // Verfügbarkeit
    if (!metrics->available) {
        if (!node_config->optional) {
            strncpy(alerts[alert_count].level, "CRITICAL", sizeof(alerts[alert_count].level) - 1);
            snprintf(alerts[alert_count].message, sizeof(alerts[alert_count].message),
                     "Node %s nicht erreichbar!", node_config->name);
            alert_count++;
        }
    } else {
        // CPU
        if (metrics->has_cpu && metrics->cpu > 90) {
            strncpy(alerts[alert_count].level, "WARNING", sizeof(alerts[alert_count].level) - 1);
            snprintf(alerts[alert_count].message, sizeof(alerts[alert_count].message),
                     "Node %s: CPU bei %.1f%%", node_config->name, metrics->cpu);
            alert_count++;
        }
        
        // RAM
        if (metrics->has_ram && metrics->ram > 90) {
            strncpy(alerts[alert_count].level, "WARNING", sizeof(alerts[alert_count].level) - 1);
            snprintf(alerts[alert_count].message, sizeof(alerts[alert_count].message),
                     "Node %s: RAM bei %.1f%%", node_config->name, metrics->ram);
            alert_count++;
        }
        
        // Disk
        int disk_threshold = node_config->disk_warning > 0 ? node_config->disk_warning : 85;
        if (metrics->has_disk && metrics->disk > disk_threshold) {
            if (metrics->disk > 95) {
                strncpy(alerts[alert_count].level, "CRITICAL", sizeof(alerts[alert_count].level) - 1);
            } else {
                strncpy(alerts[alert_count].level, "WARNING", sizeof(alerts[alert_count].level) - 1);
            }
            snprintf(alerts[alert_count].message, sizeof(alerts[alert_count].message),
                     "Node %s: Disk bei %d%%", node_config->name, metrics->disk);
            alert_count++;
        }
        
        // Gateway
        if (node_config->critical && metrics->has_gateway && 
            strcmp(metrics->gateway_status, "inactive") == 0) {
            strncpy(alerts[alert_count].level, "CRITICAL", sizeof(alerts[alert_count].level) - 1);
            snprintf(alerts[alert_count].message, sizeof(alerts[alert_count].message),
                     "Node %s: OpenClaw Gateway nicht aktiv!", node_config->name);
            alert_count++;
        }
    }
    
    return alert_count;
}

void send_alert(Alert* alert) {
    char cmd[2048];
    snprintf(cmd, sizeof(cmd), 
        "python3 \"%s/skills/channel-status-agent/scripts/channel_status.py\" "
        "--type alert --message \"%s: %s\" 2>/dev/null",
        WORKSPACE, alert->level, alert->message);
    
    if (system(cmd) != 0) {
        log_message("Failed to send alert", "ERROR");
    } else {
        char msg[512];
        snprintf(msg, sizeof(msg), "Alert sent: %s", alert->message);
        log_message(msg, "INFO");
    }
}

void add_node(const char* id, const char* name, const char* host, const char* user,
              const char* ssh_key, const char* ssh_opts, int port, int critical,
              int optional, int disk_warning) {
    if (node_count >= MAX_NODES) return;
    
    Node* node = &NODES[node_count];
    strncpy(node->id, id, sizeof(node->id) - 1);
    strncpy(node->name, name, sizeof(node->name) - 1);
    strncpy(node->host, host, sizeof(node->host) - 1);
    strncpy(node->user, user, sizeof(node->user) - 1);
    if (ssh_key) strncpy(node->ssh_key, ssh_key, sizeof(node->ssh_key) - 1);
    if (ssh_opts) strncpy(node->ssh_opts, ssh_opts, sizeof(node->ssh_opts) - 1);
    node->port = port;
    node->critical = critical;
    node->optional = optional;
    node->disk_warning = disk_warning;
    
    node_count++;
}

void init_nodes() {
    add_node("node1", "Node 1", "localhost", "openclaw", NULL, NULL, 0, 1, 0, 0);
    add_node("node2", "Node 2", "10.10.0.2", "root", "~/.ssh/id_rsa", "-o ConnectTimeout=10 -o BatchMode=yes", 0, 0, 0, 0);
    add_node("node3", "Node 3", "localhost", "root", NULL, "-p 18794 -o ConnectTimeout=10 -o BatchMode=yes", 18794, 0, 0, 85);
    add_node("node5", "Redmi", "192.168.1.x", "openclaw", NULL, NULL, 0, 0, 1, 0);
}

Node* find_node(const char* node_id) {
    for (int i = 0; i < node_count; i++) {
        if (strcmp(NODES[i].id, node_id) == 0) {
            return &NODES[i];
        }
    }
    return NULL;
}

int main(int argc, char* argv[]) {
    init_paths();
    init_nodes();
    
    char node_arg[32] = "all";
    char check_arg[32] = "all";
    int alert_flag = 0;
    
    // Kommandozeilenargumente parsen
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--node") == 0 && i + 1 < argc) {
            strncpy(node_arg, argv[++i], sizeof(node_arg) - 1);
        } else if (strcmp(argv[i], "--check") == 0 && i + 1 < argc) {
            strncpy(check_arg, argv[++i], sizeof(check_arg) - 1);
        } else if (strcmp(argv[i], "--alert") == 0) {
            alert_flag = 1;
        }
    }
    
    // Nodes bestimmen
    Node* nodes_to_check[MAX_NODES];
    int nodes_to_check_count = 0;
    
    if (strcmp(node_arg, "all") == 0) {
        for (int i = 0; i < node_count; i++) {
            nodes_to_check[nodes_to_check_count++] = &NODES[i];
        }
    } else {
        Node* node = find_node(node_arg);
        if (node) {
            nodes_to_check[nodes_to_check_count++] = node;
        } else {
            char error_msg[256];
            snprintf(error_msg, sizeof(error_msg), "Unknown node: %s", node_arg);
            log_message(error_msg, "ERROR");
            return 1;
        }
    }
    
    // Health-Checks durchführen
    Alert all_alerts[100];
    int total_alerts = 0;
    
    for (int i = 0; i < nodes_to_check_count; i++) {
        Node* node_config = nodes_to_check[i];
        char msg[256];
        snprintf(msg, sizeof(msg), "Checking %s (%s)", node_config->name, node_config->id);
        log_message(msg, "INFO");
        
        // Ping
        if (strcmp(check_arg, "ping") == 0 || strcmp(check_arg, "all") == 0) {
            if (strcmp(node_config->host, "localhost") != 0) {
                int ping_ok = check_ping(node_config->host, 10);
                log_message(ping_ok ? "  Ping: OK" : "  Ping: FAILED", "INFO");
            }
        }
        
        // SSH
        if (strcmp(check_arg, "ssh") == 0 || strcmp(check_arg, "all") == 0) {
            int ssh_ok = check_ssh(node_config);
            log_message(ssh_ok ? "  SSH: OK" : "  SSH: FAILED", "INFO");
        }
        
        // Metriken
        if (strcmp(check_arg, "metrics") == 0 || strcmp(check_arg, "all") == 0) {
            Metrics metrics = get_node_metrics(node_config);
            
            if (metrics.available) {
                char metric_msg[256];
                if (metrics.has_cpu) {
                    snprintf(metric_msg, sizeof(metric_msg), "  CPU: %.1f%%", metrics.cpu);
                    log_message(metric_msg, "INFO");
                } else {
                    log_message("  CPU: N/A", "INFO");
                }
                
                if (metrics.has_ram) {
                    snprintf(metric_msg, sizeof(metric_msg), "  RAM: %.1f%%", metrics.ram);
                    log_message(metric_msg, "INFO");
                } else {
                    log_message("  RAM: N/A", "INFO");
                }
                
                if (metrics.has_disk) {
                    snprintf(metric_msg, sizeof(metric_msg), "  Disk: %d%%", metrics.disk);
                    log_message(metric_msg, "INFO");
                } else {
                    log_message("  Disk: N/A", "INFO");
                }
                
                if (metrics.has_load) {
                    snprintf(metric_msg, sizeof(metric_msg), "  Load: %.2f", metrics.load);
                    log_message(metric_msg, "INFO");
                } else {
                    log_message("  Load: N/A", "INFO");
                }
            } else {
                log_message("  Metrics: UNAVAILABLE", "INFO");
            }
            
            // Alerts prüfen
            Alert node_alerts[20];
            int node_alert_count = check_alerts(node_config, &metrics, node_alerts);
            
            for (int j = 0; j < node_alert_count; j++) {
                if (total_alerts < 100) {
                    all_alerts[total_alerts++] = node_alerts[j];
                }
            }
        }
    }
    
    // Alerts senden
    if (alert_flag && total_alerts > 0) {
        char alert_msg[128];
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
    
    return 0;
}
