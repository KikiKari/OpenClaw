// abstraction-provenance: {"artifact_sha256": "3783ee3e73941a279a0764865aaeb3ff000b69f08d58afe2376a618844e0359d", "source_sha256": "cb5f3c66f2f8ef6dd2ba9a71832aceb3d4c3af596567dad4241cf94d8e3fd8ba", "target_language": "c"}
// setup-auth-system.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/setup-auth-system.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

static void fail(const char *message)
{
    if (message != NULL) {
        perror(message);
    }
    exit(1);
}

static char *join_path(const char *left, const char *right)
{
    size_t left_len = strlen(left);
    size_t right_len = strlen(right);
    int needs_slash = left_len > 0 && left[left_len - 1] != '/';
    char *result = malloc(left_len + (size_t)needs_slash + right_len + 1);

    if (result == NULL) {
        fail("malloc");
    }

    memcpy(result, left, left_len);
    if (needs_slash) {
        result[left_len++] = '/';
    }
    memcpy(result + left_len, right, right_len + 1);
    return result;
}

static char *find_script_path(const char *arg0)
{
    if (strchr(arg0, '/') != NULL) {
        return strdup(arg0);
    }

    const char *path = getenv("PATH");
    if (path == NULL) {
        return strdup(arg0);
    }

    const char *part = path;
    while (1) {
        const char *end = strchr(part, ':');
        size_t len = end == NULL ? strlen(part) : (size_t)(end - part);
        char *directory;

        if (len == 0) {
            directory = strdup(".");
        } else {
            directory = malloc(len + 1);
            if (directory != NULL) {
                memcpy(directory, part, len);
                directory[len] = '\0';
            }
        }

        if (directory == NULL) {
            fail("malloc");
        }

        char *candidate = join_path(directory, arg0);
        free(directory);

        if (access(candidate, X_OK) == 0) {
            return candidate;
        }
        free(candidate);

        if (end == NULL) {
            break;
        }
        part = end + 1;
    }

    return strdup(arg0);
}

static char *get_script_directory(const char *arg0)
{
    char *script_path = find_script_path(arg0);
    if (script_path == NULL) {
        fail("strdup");
    }

    char *slash = strrchr(script_path, '/');
    char *directory;

    if (slash == NULL) {
        directory = strdup(".");
    } else if (slash == script_path) {
        directory = strdup("/");
    } else {
        size_t length = (size_t)(slash - script_path);
        directory = malloc(length + 1);
        if (directory != NULL) {
            memcpy(directory, script_path, length);
            directory[length] = '\0';
        }
    }
    free(script_path);

    if (directory == NULL) {
        fail("malloc");
    }

    char original_directory[PATH_MAX];
    if (getcwd(original_directory, sizeof(original_directory)) == NULL) {
        fail("getcwd");
    }

    if (chdir(directory) != 0) {
        fail("cd");
    }

    char resolved_directory[PATH_MAX];
    if (getcwd(resolved_directory, sizeof(resolved_directory)) == NULL) {
        fail("pwd");
    }

    if (chdir(original_directory) != 0) {
        fail("cd");
    }

    free(directory);
    char *result = strdup(resolved_directory);
    if (result == NULL) {
        fail("strdup");
    }
    return result;
}

static int run_command(char *const argv[])
{
    pid_t child = fork();
    if (child < 0) {
        fail("fork");
    }

    if (child == 0) {
        execvp(argv[0], argv);
        perror(argv[0]);
        _exit(127);
    }

    int status;
    while (waitpid(child, &status, 0) < 0) {
        if (errno != EINTR) {
            fail("waitpid");
        }
    }

    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }
    return 1;
}

static void run_required(char *const argv[])
{
    int status = run_command(argv);
    if (status != 0) {
        exit(status);
    }
}

static char *read_line(void)
{
    char *line = NULL;
    size_t capacity = 0;
    ssize_t length = getline(&line, &capacity, stdin);

    if (length < 0 || length == 0 || line[length - 1] != '\n') {
        free(line);
        exit(1);
    }

    line[length - 1] = '\0';
    return line;
}

static void print_line(const char *text)
{
    puts(text);
}

int main(int argc, char **argv)
{
    (void)argc;

    char *script_dir = get_script_directory(argv[0]);
    char *status_script = join_path(script_dir, "claude-auth-status.sh");

    print_line("=== OpenClaw Auth System Setup ===");
    print_line("");

    print_line("Step 1: Checking current auth status...");
    char *status_args[] = {status_script, "full", NULL};
    (void)run_command(status_args);
    print_line("");

    print_line("Step 2: Long-lived token setup");
    print_line("");
    print_line("Option A: Use 'claude setup-token' (recommended)");
    print_line("  - Creates a long-lived API token");
    print_line("  - No daily re-auth needed");
    print_line("  - Run: claude setup-token");
    print_line("");
    print_line("Would you like to set up a long-lived token now? [y/N]");
    fflush(stdout);

    char *setup_token = read_line();
    if (setup_token[0] == 'y' || setup_token[0] == 'Y') {
        print_line("");
        print_line("Opening https://console.anthropic.com/settings/api-keys");
        print_line("Create a new key or copy existing one, then paste below.");
        print_line("");
        char *claude_args[] = {"claude", "setup-token", NULL};
        run_required(claude_args);
    }
    free(setup_token);

    print_line("");

    print_line("Step 3: Auth monitoring setup");
    print_line("");
    print_line("The auth monitor checks expiry every 30 minutes and notifies you.");
    print_line("");
    print_line("Configure notification channels:");
    print_line("");
    print_line("  ntfy.sh: Free push notifications to your phone");
    print_line("  1. Install ntfy app on your phone");
    print_line("  2. Subscribe to a topic (e.g., 'openclaw-alerts')");
    print_line("");
    print_line("Enter ntfy.sh topic (or leave blank to skip):");
    fflush(stdout);

    char *ntfy_topic = read_line();

    print_line("");
    print_line("  OpenClaw message: Send warning via OpenClaw itself");
    print_line("Enter your phone number for alerts (or leave blank to skip):");
    fflush(stdout);

    char *phone_number = read_line();

    char *systemd_dir = join_path(script_dir, "systemd");
    char *service_file = join_path(systemd_dir, "openclaw-auth-monitor.service");

    if (ntfy_topic[0] != '\0') {
        size_t length = strlen(ntfy_topic) + 64;
        char *expression = malloc(length);
        if (expression == NULL) {
            fail("malloc");
        }
        snprintf(expression, length,
                 "s|# Environment=NOTIFY_NTFY=.*|Environment=NOTIFY_NTFY=%s|",
                 ntfy_topic);
        char *sed_args[] = {"sed", "-i", expression, service_file, NULL};
        run_required(sed_args);
        free(expression);
    }

    if (phone_number[0] != '\0') {
        size_t length = strlen(phone_number) + 64;
        char *expression = malloc(length);
        if (expression == NULL) {
            fail("malloc");
        }
        snprintf(expression, length,
                 "s|# Environment=NOTIFY_PHONE=.*|Environment=NOTIFY_PHONE=%s|",
                 phone_number);
        char *sed_args[] = {"sed", "-i", expression, service_file, NULL};
        run_required(sed_args);
        free(expression);
    }

    free(ntfy_topic);
    free(phone_number);

    print_line("");
    print_line("Installing systemd timer...");

    const char *home = getenv("HOME");
    if (home == NULL) {
        fprintf(stderr, "HOME: unbound variable\n");
        exit(1);
    }

    char *config_dir = join_path(home, ".config");
    char *systemd_config_dir = join_path(config_dir, "systemd");
    char *user_units_dir = join_path(systemd_config_dir, "user");

    char *mkdir_args[] = {"mkdir", "-p", user_units_dir, NULL};
    run_required(mkdir_args);

    char *timer_file = join_path(systemd_dir, "openclaw-auth-monitor.timer");
    char *copy_service_args[] = {"cp", service_file, user_units_dir, NULL};
    run_required(copy_service_args);
    char *copy_timer_args[] = {"cp", timer_file, user_units_dir, NULL};
    run_required(copy_timer_args);

    char *daemon_reload_args[] = {"systemctl", "--user", "daemon-reload", NULL};
    run_required(daemon_reload_args);
    char *enable_timer_args[] = {
        "systemctl", "--user", "enable", "--now",
        "openclaw-auth-monitor.timer", NULL
    };
    run_required(enable_timer_args);

    print_line("Auth monitor installed and running.");
    print_line("");

    print_line("Step 4: Termux widget setup (for phone)");
    print_line("");
    print_line("To set up quick auth from your phone:");
    print_line("");
    print_line("1. Install Termux and Termux:Widget from F-Droid");
    print_line("2. Create ~/.shortcuts/ directory in Termux:");
    print_line("   mkdir -p ~/.shortcuts");
    print_line("");
    printf("3. Copy the widget scripts:\n");
    printf("   scp %s/termux-quick-auth.sh phone:~/.shortcuts/ClawdAuth\n",
           script_dir);
    printf("   scp %s/termux-auth-widget.sh phone:~/.shortcuts/ClawdAuth-Full\n",
           script_dir);
    print_line("");
    print_line("4. Make them executable on phone:");
    print_line("   ssh phone 'chmod +x ~/.shortcuts/Clawd*'");
    print_line("");
    print_line("5. Add Termux:Widget to your home screen");
    print_line("6. Tap the widget to see your auth scripts");
    print_line("");
    print_line("The quick widget (ClawdAuth) shows status and opens auth URL if needed.");
    print_line("The full widget (ClawdAuth-Full) provides guided re-auth flow.");
    print_line("");

    print_line("=== Setup Complete ===");
    print_line("");
    print_line("What's configured:");
    printf("  - Auth status: %s\n", status_script);

    char *mobile_reauth = join_path(script_dir, "mobile-reauth.sh");
    char *auth_monitor = join_path(script_dir, "auth-monitor.sh");

    printf("  - Mobile re-auth: %s\n", mobile_reauth);
    print_line("  - Auth monitor: systemctl --user status openclaw-auth-monitor.timer");
    print_line("");
    print_line("Quick commands:");
    printf("  Check auth:  %s\n", status_script);
    printf("  Re-auth:     %s\n", mobile_reauth);
    printf("  Test monitor: %s\n", auth_monitor);
    print_line("");

    free(auth_monitor);
    free(mobile_reauth);
    free(user_units_dir);
    free(systemd_config_dir);
    free(config_dir);
    free(timer_file);
    free(service_file);
    free(systemd_dir);
    free(status_script);
    free(script_dir);
    return 0;
}
