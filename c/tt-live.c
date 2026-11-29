// abstraction-provenance: {"artifact_sha256": "63eab72bb47eaa14882bae7661526701097de6ce76eaa44fece2b3207e5b78d5", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "c"}
// tt-live.sh — portiert nach c
// Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>

#define MAX_PATH 4096
#define MAX_CMD 8192

static char script_dir[MAX_PATH];
static char py_core[MAX_PATH];
static char workspace[MAX_PATH];
static char log_dir[MAX_PATH];
static char events_dir[MAX_PATH];

void err(const char *msg) {
    fprintf(stderr, "%s\n", msg);
}

void err_fmt(const char *fmt, const char *arg) {
    fprintf(stderr, fmt, arg);
    fprintf(stderr, "\n");
}

void resolve_script_dir() {
    ssize_t len = readlink("/proc/self/exe", script_dir, sizeof(script_dir) - 1);
    if (len != -1) {
        script_dir[len] = '\0';
        char *slash = strrchr(script_dir, '/');
        if (slash) {
            *slash = '\0';
        }
    } else {
        strcpy(script_dir, ".");
    }
}

void init_paths() {
    resolve_script_dir();
    
    snprintf(py_core, sizeof(py_core), "%s/tt_live.py", script_dir);
    
    char *ws_env = getenv("TT_LIVE_WORKSPACE");
    if (ws_env && strlen(ws_env) > 0) {
        strncpy(workspace, ws_env, sizeof(workspace) - 1);
    } else {
        snprintf(workspace, sizeof(workspace), "%s/.openclaw/workspace/tiktok-monitor", getenv("HOME"));
    }
    
    snprintf(log_dir, sizeof(log_dir), "%s/logs", workspace);
    snprintf(events_dir, sizeof(events_dir), "%s/state/tt-live", workspace);
}

void usage() {
    printf(
"Usage:\n"
"  tt-live.sh check  <username> [--room-info]\n"
"  tt-live.sh url    <username> [--verbose|-v] [--json]\n"
"  tt-live.sh daemon <username> [--hours N] [--poll-min M]\n"
"  tt-live.sh help | --help | -h\n"
"\n"
"Subcommands:\n"
"  check    One-shot live status check; JSON to stdout.\n"
"           --room-info: when live, add an 'info' object (title, viewers, …).\n"
"           Exit 0 = live, 1 = offline, 2 = error.\n"
"\n"
"  url      Resolve current m3u8 stream URL.\n"
"           Default: bare URL to stdout. --json: one JSON object\n"
"           {url, source, room_id, unique_id, nickname, info, qualities}.\n"
"           Exit 0 = ok, 1 = offline, 2 = error.\n"
"\n"
"  daemon   Spawn a background daemon that polls the user for --hours hours\n"
"           (default 24) at --poll-min minute intervals (minimum 10).\n"
"           Prints pid, log path, workspace, and events dir to stdout.\n"
"           Exit 0 = spawned, 2 = spawn failed.\n"
"\n"
"Environment:\n"
"  TT_LIVE_WORKSPACE   Workspace root.\n"
"                      Default: ~/.openclaw/workspace/tiktok-monitor\n"
);
}

int require_python() {
    if (system("which python3 > /dev/null 2>&1") != 0) {
        err("error: python3 not found on PATH");
        return 0;
    }
    return 1;
}

int require_core() {
    if (access(py_core, F_OK) != 0) {
        err_fmt("error: tt_live.py not found at: %s", py_core);
        return 0;
    }
    return 1;
}

int exec_subcommand(int argc, char *argv[]) {
    if (argc < 2) {
        usage();
        return 0;
    }
    
    char **cmd_args = malloc((argc + 4) * sizeof(char*));
    int cmd_argc = 0;
    
    cmd_args[cmd_argc++] = "python3";
    cmd_args[cmd_argc++] = py_core;
    cmd_args[cmd_argc++] = argv[1];
    
    for (int i = 2; i < argc; i++) {
        cmd_args[cmd_argc++] = argv[i];
    }
    cmd_args[cmd_argc] = NULL;
    
    execvp("python3", cmd_args);
    perror("exec failed");
    free(cmd_args);
    return 2;
}

int daemon_subcommand(int argc, char *argv[]) {
    if (argc < 3) {
        err("error: daemon requires a username argument");
        err("");
        usage();
        return 2;
    }
    
    char *username = argv[2];
    
    // Validate username
    if (username[0] == '-' || strchr(username, '/') || strchr(username, '\\') || strlen(username) == 0) {
        err_fmt("error: invalid username argument: %s", username);
        return 2;
    }
    
    // Create log directory
    if (mkdir(log_dir, 0755) != 0 && errno != EEXIST) {
        perror("mkdir log_dir failed");
        return 2;
    }
    
    // Generate timestamp
    time_t now = time(NULL);
    struct tm *utc_tm = gmtime(&now);
    char timestamp[32];
    strftime(timestamp, sizeof(timestamp), "%Y%m%dT%H%M%SZ", utc_tm);
    
    // Create log filename
    char log_file[MAX_PATH];
    snprintf(log_file, sizeof(log_file), "%s/daemon-%s-%s.log", log_dir, username, timestamp);
    
    // Fork process
    pid_t pid = fork();
    if (pid < 0) {
        perror("fork failed");
        return 2;
    }
    
    if (pid == 0) {
        // Child process
        // Redirect stdout and stderr to log file
        int fd = open(log_file, O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (fd < 0) {
            perror("open log file failed");
            exit(2);
        }
        
        dup2(fd, STDOUT_FILENO);
        dup2(fd, STDERR_FILENO);
        close(fd);
        
        // Prepare arguments for python
        char **cmd_args = malloc((argc + 4) * sizeof(char*));
        int cmd_argc = 0;
        
        cmd_args[cmd_argc++] = "python3";
        cmd_args[cmd_argc++] = py_core;
        cmd_args[cmd_argc++] = "daemon";
        
        for (int i = 2; i < argc; i++) {
            cmd_args[cmd_argc++] = argv[i];
        }
        cmd_args[cmd_argc] = NULL;
        
        execvp("python3", cmd_args);
        perror("exec failed");
        exit(2);
    } else {
        // Parent process
        sleep(1);
        
        // Check if child is still running
        if (kill(pid, 0) != 0) {
            err("error: daemon exited immediately. Check log:");
            err_fmt("  %s", log_file);
            return 2;
        }
        
        // Print daemon info
        printf("pid=%d\n", pid);
        printf("username=%s\n", username);
        printf("workspace=%s\n", workspace);
        printf("log=%s\n", log_file);
        printf("events_dir=%s\n", events_dir);
        return 0;
    }
}

int main(int argc, char *argv[]) {
    init_paths();
    
    if (argc < 2) {
        usage();
        return 0;
    }
    
    char *subcommand = argv[1];
    
    if (strcmp(subcommand, "check") == 0) {
        if (!require_python() || !require_core()) return 2;
        return exec_subcommand(argc, argv);
    }
    else if (strcmp(subcommand, "url") == 0) {
        if (!require_python() || !require_core()) return 2;
        return exec_subcommand(argc, argv);
    }
    else if (strcmp(subcommand, "daemon") == 0) {
        if (!require_python() || !require_core()) return 2;
        return daemon_subcommand(argc, argv);
    }
    else if (strcmp(subcommand, "help") == 0 || strcmp(subcommand, "-h") == 0 || strcmp(subcommand, "--help") == 0) {
        usage();
        return 0;
    }
    else {
        err_fmt("error: unknown subcommand: %s", subcommand);
        err("");
        usage();
        return 2;
    }
}
