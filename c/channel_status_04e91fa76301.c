// abstraction-provenance: {"artifact_sha256": "d4709ea0adcc8e34c229f9b684093ba26dcd34a3d108db979802e93c7a83599d", "source_sha256": "705cb2cc5900c507db1038d107f06e2f8452a95c37d0611cd27dfe2ed61dd498", "target_language": "c"}
// channel_status.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/channel-status-agent/scripts/channel_status.py
// auch in: OpenClaw@gateway2:skills/channel-status-agent/scripts/channel_status.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>
#include <unistd.h>

#define WORKSPACE "/home/openclaw/.openclaw/workspace"
#define LOGS_DB WORKSPACE "/db/logs.db"
#define CONFIG_FILE WORKSPACE "/config/channel-status.json"
#define LOG_FILE WORKSPACE "/logs/channel-status.log"

void log_message(const char* message, const char* level) {
    time_t now;
    struct tm *tm_info;
    char timestamp[20];
    
    time(&now);
    tm_info = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", tm_info);
    
    char entry[1024];
    snprintf(entry, sizeof(entry), "[%s] [%s] %s\n", timestamp, level, message);
    
    printf("%s", entry);
    
    FILE *log_fp = fopen(LOG_FILE, "a");
    if (log_fp != NULL) {
        fputs(entry, log_fp);
        fclose(log_fp);
    }
}

char* get_system_status() {
    static char status[4096];
    time_t now;
    struct tm *tm_info;
    char timestamp[32];
    
    time(&now);
    tm_info = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    
    snprintf(status, sizeof(status),
        "{\n"
        "  \"timestamp\": \"%s\",\n"
        "  \"nodes\": {\n"
        "    \"node1\": {\"name\": \"Gateway\", \"status\": \"online\"},\n"
        "    \"node2\": {\"name\": \"Worker\", \"status\": \"online\"},\n"
        "    \"node3\": {\"name\": \"Relay\", \"status\": \"offline\", \"reason\": \"disk full\"},\n"
        "    \"node5\": {\"name\": \"Redmi\", \"status\": \"intermittent\"},\n"
        "    \"node7\": {\"name\": \"Docker\", \"status\": \"planned\"}\n"
        "  },\n"
        "  \"agents\": {\n"
        "    \"active_crons\": \"unknown\"\n"
        "  },\n"
        "  \"system\": {}\n"
        "}\n",
        timestamp
    );
    
    return status;
}

char* format_daily_status(const char* status_json) {
    static char message[2048];
    time_t now;
    struct tm *tm_info;
    char datetime_str[20];
    
    time(&now);
    tm_info = localtime(&now);
    strftime(datetime_str, sizeof(datetime_str), "%Y-%m-%d %H:%M", tm_info);
    
    snprintf(message, sizeof(message),
        "📊 **Täglicher Status-Report**\n"
        "🗓️ %s\n\n"
        "**🖥️ Nodes (2/5 online):**\n"
        "🟢 Gateway: online\n"
        "🟢 Worker: online\n"
        "🔴 Relay: offline (disk full)\n"
        "🟡 Redmi: intermittent\n"
        "🟡 Docker: planned\n\n"
        "**🤖 Agents:**\n"
        "Aktive Cron-Jobs: unknown\n",
        datetime_str
    );
    
    return message;
}

char* format_weekly_status() {
    static char message[1024];
    time_t now;
    struct tm *tm_info;
    char week_str[3];
    char year_str[5];
    
    time(&now);
    tm_info = localtime(&now);
    strftime(week_str, sizeof(week_str), "%V", tm_info);
    strftime(year_str, sizeof(year_str), "%Y", tm_info);
    
    snprintf(message, sizeof(message),
        "📈 **Wöchentlicher Report**\n"
        "📅 Woche %s - %s\n\n"
        "**Zusammenfassung:**\n"
        "- 5 aktive Sub-Agents\n"
        "- 11 Skills synchronisiert\n"
        "- 3 neue Features implementiert\n\n"
        "**Top-Ereignisse:**\n"
        "1. ClawHub-Git Sync implementiert ✅\n"
        "2. Node 3 Disk voll (95%%) ⚠️\n"
        "3. Channel-Status-Agent aktiviert 🆕\n\n"
        "**Geplante Wartungen:**\n"
        "- Node 3: Disk-Cleanup erforderlich\n"
        "- Node 7: Docker-Setup ausstehend\n",
        week_str, year_str
    );
    
    return message;
}

int send_to_channel(const char* message, const char* channel_type, const char* channel_id) {
    if (strcmp(channel_type, "telegram") == 0) {
        char cmd[1024];
        snprintf(cmd, sizeof(cmd), 
            "openclaw message send --target %s --message '%s' 2>&1", 
            channel_id, message);
        
        int result = system(cmd);
        if (result == 0) {
            char log_msg[256];
            snprintf(log_msg, sizeof(log_msg), "Message sent to %s %s", channel_type, channel_id);
            log_message(log_msg, "INFO");
            return 1;
        } else {
            log_message("Failed to send message", "ERROR");
            return 0;
        }
    } else {
        char warn_msg[256];
        snprintf(warn_msg, sizeof(warn_msg), "Channel type %s not implemented", channel_type);
        log_message(warn_msg, "WARN");
        return 0;
    }
}

int main(int argc, char *argv[]) {
    const char *type = NULL;
    const char *message_arg = NULL;
    const char *channel = "-1002381931352";
    int dry_run = 0;
    
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--type") == 0 && i + 1 < argc) {
            type = argv[++i];
        } else if (strcmp(argv[i], "--message") == 0 && i + 1 < argc) {
            message_arg = argv[++i];
        } else if (strcmp(argv[i], "--channel") == 0 && i + 1 < argc) {
            channel = argv[++i];
        } else if (strcmp(argv[i], "--dry-run") == 0) {
            dry_run = 1;
        }
    }
    
    if (!type) {
        fprintf(stderr, "Error: --type is required\n");
        return 1;
    }
    
    char log_start[256];
    snprintf(log_start, sizeof(log_start), "Starting %s status update", type);
    log_message(log_start, "INFO");
    
    char *status = get_system_status();
    char *message = NULL;
    
    if (strcmp(type, "daily") == 0) {
        message = format_daily_status(status);
    } else if (strcmp(type, "weekly") == 0) {
        message = format_weekly_status();
    } else if (strcmp(type, "alert") == 0) {
        static char alert_msg[512];
        snprintf(alert_msg, sizeof(alert_msg), "🚨 **ALERT**\n%s", message_arg ? message_arg : "Manual alert");
        message = alert_msg;
    } else {
        fprintf(stderr, "Error: Invalid type. Use daily, weekly, or alert\n");
        return 1;
    }
    
    if (dry_run) {
        printf("\n--- DRY RUN ---\n%s\n--- END ---\n", message);
    } else {
        send_to_channel(message, "telegram", channel);
    }
    
    log_message("Status update completed", "INFO");
    
    return 0;
}
