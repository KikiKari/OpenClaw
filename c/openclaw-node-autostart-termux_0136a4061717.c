// abstraction-provenance: {"artifact_sha256": "bf49822fa82dc6d2f710f617a0d7d73cc2236b537b65cafc52ebca1da12a8824", "source_sha256": "dd115a5287b5db772bd4af098a6620a66b294c0e327633048101753a48a3976b", "target_language": "c"}
// openclaw-node-autostart-termux.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-node-autostart-termux.sh
// auch in: OpenClaw@gateway2:scripts/openclaw-node-autostart-termux.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <time.h>
#include <sys/wait.h>

#define SESSION "openclaw-node"
#define LOGFILE "%s/.openclaw/node.log"
#define GATEWAY "10.10.0.1"
#define PORT "18789"

void log_message(const char *message) {
    FILE *logfile;
    char logfile_path[256];
    time_t now;
    struct tm *timeinfo;
    char timestamp[20];

    snprintf(logfile_path, sizeof(logfile_path), LOGFILE, getenv("HOME"));

    logfile = fopen(logfile_path, "a");
    if (logfile == NULL) {
        perror("Failed to open log file");
        return;
    }

    time(&now);
    timeinfo = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", timeinfo);

    fprintf(logfile, "[%s] %s\n", timestamp, message);
    fclose(logfile);
}

int session_exists() {
    // This is a simplified check. In practice, you might need to use
    // tmux list-sessions and parse the output.
    char command[256];
    snprintf(command, sizeof(command), "tmux has-session -t %s 2>/dev/null", SESSION);
    return system(command) == 0;
}

void create_session_and_start_openclaw() {
    char command[1024];
    char logfile_path[256];
    char full_command[2048];

    snprintf(logfile_path, sizeof(logfile_path), LOGFILE, getenv("HOME"));

    snprintf(command, sizeof(command),
        "while true; do "
        "echo \"[$(date)] Starting OpenClaw Node Mode...\" | tee -a '%s'; "
        "if ! ping -c 1 -W 3 %s >/dev/null 2>&1; then "
        "echo \"[$(date)] FEHLER: WireGuard Gateway %s nicht erreichbar!\" | tee -a '%s'; "
        "echo \"[$(date)] Warte 10 Sekunden...\" | tee -a '%s'; "
        "sleep 10; "
        "continue; "
        "fi; "
        "openclaw node run --host %s --port %s 2>&1 | tee -a '%s'; "
        "echo \"[$(date)] OpenClaw beendet. Neustart in 5 Sekunden...\" | tee -a '%s'; "
        "sleep 5; "
        "done",
        logfile_path, GATEWAY, GATEWAY, logfile_path, logfile_path, GATEWAY, PORT, logfile_path, logfile_path);

    snprintf(full_command, sizeof(full_command), "tmux new-session -d -s %s -n \"node\" \"%s\"", SESSION, command);

    system(full_command);
}

int main() {
    char log_dir[256];
    char message[512];

    // Create log directory
    snprintf(log_dir, sizeof(log_dir), "%s/.openclaw", getenv("HOME"));
    mkdir(log_dir, 0755);

    // Check if tmux session already running
    if (session_exists()) {
        snprintf(message, sizeof(message), "OpenClaw Node läuft bereits in tmux Session '%s'", SESSION);
        log_message(message);
        return 0;
    }

    // Create new tmux session and start OpenClaw
    create_session_and_start_openclaw();

    snprintf(message, sizeof(message), "OpenClaw Node Autostart aktiviert (tmux Session: %s)", SESSION);
    log_message(message);

    // Optional: tmux attach hint if started interactively
    if (isatty(STDOUT_FILENO)) {
        printf("OpenClaw Node Mode gestartet in tmux Session '%s'\n", SESSION);
        printf("Zum Anschauen: tmux attach -t %s\n", SESSION);
        printf("Log-Datei: %s\n", getenv("HOME"));
    }

    return 0;
}
