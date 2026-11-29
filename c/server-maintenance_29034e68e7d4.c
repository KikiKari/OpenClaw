// abstraction-provenance: {"artifact_sha256": "ccd9584e3e1adf5cc4625104a66f33a9599739496b9aadd6e7af1c2b77adb410", "source_sha256": "38390e5c16266050829f3193f79ca05d8ec898095dc834f407431d87ecfadeb8", "target_language": "c"}
// server-maintenance.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/server-maintenance.sh
// auch in: OpenClaw@gateway2:scripts/server-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <string.h>
#include <unistd.h>

#define LOG_FILE "/var/log/server-maintenance.log"
#define RAM_TOTAL 8192  // 8GB in MB
#define RED "\033[0;31m"
#define GREEN "\033[0;32m"
#define YELLOW "\033[1;33m"
#define NC "\033[0m"

void log_message(const char* msg) {
    FILE* file = fopen(LOG_FILE, "a");
    if (file) {
        fprintf(file, "%s\n", msg);
        fclose(file);
    }
    printf("%s\n", msg);
}

char* get_timestamp() {
    static char buffer[64];
    time_t t = time(NULL);
    struct tm tm = *localtime(&t);
    strftime(buffer, sizeof(buffer), "%Y-%m-%d %H:%M:%S", &tm);
    return buffer;
}

void run_command_log_output(const char* cmd, int lines) {
    FILE* pipe = popen(cmd, "r");
    if (!pipe) return;

    char line[256];
    int count = 0;
    while (fgets(line, sizeof(line), pipe) && count < lines) {
        line[strcspn(line, "\n")] = 0;
        char output[512];
        snprintf(output, sizeof(output), "[%s] %s", get_timestamp(), line);
        log_message(output);
        count++;
    }
    pclose(pipe);
}

int get_command_result_int(const char* cmd) {
    FILE* pipe = popen(cmd, "r");
    if (!pipe) return -1;

    char result[16];
    int val = -1;
    if (fgets(result, sizeof(result), pipe)) {
        val = atoi(result);
    }
    pclose(pipe);
    return val;
}

char* get_command_result_str(const char* cmd) {
    static char result[256];
    FILE* pipe = popen(cmd, "r");
    if (!pipe) {
        strcpy(result, "unknown");
        return result;
    }

    if (fgets(result, sizeof(result), pipe)) {
        result[strcspn(result, "\n")] = 0;
    } else {
        strcpy(result, "unknown");
    }
    pclose(pipe);
    return result;
}

int main() {
    char host[256];
    gethostname(host, sizeof(host));

    char start_msg[512];
    snprintf(start_msg, sizeof(start_msg), "[%s] === Server Maintenance Check ===", get_timestamp());
    log_message(start_msg);

    // 1. APT Update Check
    char update_msg[512];
    snprintf(update_msg, sizeof(update_msg), "[%s] Checking for updates...", get_timestamp());
    log_message(update_msg);

    run_command_log_output("apt update -qq 2>&1 | tail -5", 5);

    int updates = get_command_result_int("apt list --upgradable 2>/dev/null | wc -l");
    if (updates > 1) {
        char warn_msg[512];
        snprintf(warn_msg, sizeof(warn_msg), "[%s] ⚠️ %d packages can be upgraded", get_timestamp(), updates);
        log_message(warn_msg);
    }

    // 2. RAM Check
    char ram_msg[512];
    snprintf(ram_msg, sizeof(ram_msg), "[%s] Checking RAM usage...", get_timestamp());
    log_message(ram_msg);

    int ram_used = get_command_result_int("free -m | awk '/^Mem:/{print $3}'");
    int ram_percent = (ram_used * 100) / RAM_TOTAL;

    char ram_status[512];
    snprintf(ram_status, sizeof(ram_status), "[%s] RAM: %dMB / %dMB (%d%%)", get_timestamp(), ram_used, RAM_TOTAL, ram_percent);
    log_message(ram_status);

    if (ram_percent > 90) {
        char warn_msg[512];
        snprintf(warn_msg, sizeof(warn_msg), "[%s] 🔴 WARNING: RAM usage > 90%%!", get_timestamp());
        log_message(warn_msg);
    } else if (ram_percent > 80) {
        char warn_msg[512];
        snprintf(warn_msg, sizeof(warn_msg), "[%s] 🟡 WARNING: RAM usage > 80%%", get_timestamp());
        log_message(warn_msg);
    }

    // 3. Disk Space Check
    char disk_msg[512];
    snprintf(disk_msg, sizeof(disk_msg), "[%s] Checking disk space...", get_timestamp());
    log_message(disk_msg);

    run_command_log_output("df -h / | tail -1 | awk '{print \"Disk: \" $3 \" / \" $2 \" (\" $5 \" used)\"}'", 1);

    int disk_percent = get_command_result_int("df / | tail -1 | awk '{print $5}' | sed 's/%//'");

    if (disk_percent > 90) {
        char warn_msg[512];
        snprintf(warn_msg, sizeof(warn_msg), "[%s] 🔴 WARNING: Disk > 90%%!", get_timestamp());
        log_message(warn_msg);
    } else if (disk_percent > 80) {
        char warn_msg[512];
        snprintf(warn_msg, sizeof(warn_msg), "[%s] 🟡 WARNING: Disk > 80%%", get_timestamp());
        log_message(warn_msg);
    }

    // 4. NTP Check
    char ntp_msg[512];
    snprintf(ntp_msg, sizeof(ntp_msg), "[%s] Checking NTP sync...", get_timestamp());
    log_message(ntp_msg);

    char* ntp_status = get_command_result_str("timedatectl status | grep 'NTP synchronized:'");
    if (strstr(ntp_status, "yes")) {
        char ok_msg[512];
        snprintf(ok_msg, sizeof(ok_msg), "[%s] ✅ NTP synchronized", get_timestamp());
        log_message(ok_msg);
    } else {
        char warn_msg[512];
        snprintf(warn_msg, sizeof(warn_msg), "[%s] ⚠️ NTP not synchronized", get_timestamp());
        log_message(warn_msg);
    }

    // 5. OpenClaw Gateway Status
    char gateway_msg[512];
    snprintf(gateway_msg, sizeof(gateway_msg), "[%s] Checking OpenClaw Gateway...", get_timestamp());
    log_message(gateway_msg);

    int gateway_active = system("systemctl is-active --quiet openclaw-gateway") == 0;
    if (gateway_active) {
        char ok_msg[512];
        snprintf(ok_msg, sizeof(ok_msg), "[%s] ✅ OpenClaw Gateway running", get_timestamp());
        log_message(ok_msg);
    } else {
        char err_msg[512];
        snprintf(err_msg, sizeof(err_msg), "[%s] 🔴 OpenClaw Gateway NOT running!", get_timestamp());
        log_message(err_msg);
        system("systemctl restart openclaw-gateway");
    }

    // 6. Load Average
    char* load_output = get_command_result_str("uptime | awk -F'load average:' '{print $2}' | awk '{print $1}' | sed 's/,//'");

    char load_msg[512];
    snprintf(load_msg, sizeof(load_msg), "[%s] Load Average: %s", get_timestamp(), load_output);
    log_message(load_msg);

    char end_msg[512];
    snprintf(end_msg, sizeof(end_msg), "[%s] === Maintenance Complete ===", get_timestamp());
    log_message(end_msg);
    log_message("");

    return 0;
}
