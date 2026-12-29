// abstraction-provenance: {"artifact_sha256": "7e20645ab1209a754ec91b37361d949f224a2a131db79cbc3a6aca076aff8057", "source_sha256": "fbf046d1988d19407db864ee85d468151b410a1dc1cab4374f1f8119c6fb9897", "target_language": "c"}
// restart-mac.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/restart-mac.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <signal.h>
#include <errno.h>
#include <time.h>
#include <dirent.h>
#include <pwd.h>
#include <sys/param.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netdb.h>
#include <sys/ioctl.h>
#include <arpa/inet.h>
#include <sys/utsname.h>
#include <fcntl.h>
#include <ctype.h>
#include <stdbool.h>

#define MAX_LINE 4096
#define MAX_PATH 1024
#define MAX_ARGS 256

static char root_dir[MAX_PATH] = "";
static char app_bundle[MAX_PATH] = "";
static char app_process_pattern[MAX_LINE] = "";
static char debug_process_pattern[MAX_LINE] = "";
static char local_process_pattern[MAX_LINE] = "";
static char release_process_pattern[MAX_LINE] = "";
static char launch_agent[MAX_PATH] = "";
static char lock_dir[MAX_PATH] = "";
static char lock_pid_file[MAX_PATH] = "";
static char log_path[MAX_PATH] = "";
static char launchagent_disable_marker[MAX_PATH] = "";
static char home[MAX_PATH] = "";
static char tmpdir[MAX_PATH] = "/tmp";

static int wait_for_lock = 0;
static int no_sign = 0;
static int sign = 0;
static int auto_detect_signing = 1;
static int gateway_wait_seconds = 0;
static int attach_only = 1;

static void log_msg(const char *msg) {
    printf("%s\n", msg);
    fflush(stdout);
}

static void fail(const char *msg) {
    fprintf(stderr, "ERROR: %s\n", msg);
    exit(1);
}

static char *get_env(const char *name, const char *fallback) {
    char *val = getenv(name);
    return val ? val : fallback;
}

static void trim_trailing_newline(char *s) {
    size_t len = strlen(s);
    while (len > 0 && (s[len-1] == '\n' || s[len-1] == '\r')) {
        s[--len] = '\0';
    }
}

static void run_cmd(const char *cmd) {
    int ret = system(cmd);
    if (ret != 0) {
        char buf[MAX_LINE];
        snprintf(buf, sizeof(buf), "Command failed: %s", cmd);
        fail(buf);
    }
}

static int run_cmd_output(const char *cmd, char *out, size_t out_size) {
    FILE *fp = popen(cmd, "r");
    if (!fp) {
        return -1;
    }
    size_t n = fread(out, 1, out_size - 1, fp);
    pclose(fp);
    if (n > 0) {
        out[n] = '\0';
        trim_trailing_newline(out);
        return 0;
    }
    return -1;
}

static int file_exists(const char *path) {
    struct stat st;
    return stat(path, &st) == 0;
}

static int dir_exists(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) return 0;
    return S_ISDIR(st.st_mode);
}

static void mkdir_p(const char *path) {
    char tmp[MAX_PATH];
    snprintf(tmp, sizeof(tmp), "mkdir -p \"%s\"", path);
    run_cmd(tmp);
}

static void rm_rf(const char *path) {
    char cmd[MAX_LINE];
    snprintf(cmd, sizeof(cmd), "rm -rf \"%s\"", path);
    run_cmd(cmd);
}

static void cleanup_lock(void) {
    if (dir_exists(lock_dir)) {
        rm_rf(lock_dir);
    }
}

static int acquire_lock(void) {
    while (1) {
        char cmd[MAX_LINE];
        snprintf(cmd, sizeof(cmd), "mkdir \"%s\" 2>/dev/null", lock_dir);
        if (system(cmd) == 0) {
            FILE *fp = fopen(lock_pid_file, "w");
            if (!fp) {
                fail("Failed to write lock PID file");
            }
            fprintf(fp, "%d\n", getpid());
            fclose(fp);
            return 0;
        }

        char existing_pid_str[MAX_LINE] = "";
        if (file_exists(lock_pid_file)) {
            FILE *fp = fopen(lock_pid_file, "r");
            if (fp) {
                if (fgets(existing_pid_str, sizeof(existing_pid_str), fp)) {
                    trim_trailing_newline(existing_pid_str);
                }
                fclose(fp);
            }
        }

        if (strlen(existing_pid_str) > 0) {
            int existing_pid = atoi(existing_pid_str);
            if (existing_pid > 0 && kill(existing_pid, 0) == 0) {
                if (wait_for_lock) {
                    log_msg("Another restart is running (pid %d); waiting...", existing_pid);
                    while (kill(existing_pid, 0) == 0) {
                        sleep(1);
                    }
                    continue;
                }
                log_msg("Another restart is running (pid %d); re-run with --wait.", existing_pid);
                return -1;
            }
        }

        rm_rf(lock_dir);
    }
}

static int check_signing_keys(void) {
    char cmd[MAX_LINE];
    snprintf(cmd, sizeof(cmd), "security find-identity -p codesigning -v 2>/dev/null | grep -Eq '(Developer ID Application|Apple Distribution|Apple Development)'");
    return system(cmd) == 0;
}

static void kill_all_openclaw(void) {
    for (int i = 0; i < 10; i++) {
        char cmd[MAX_LINE];
        snprintf(cmd, sizeof(cmd), "pkill -f \"%s\" 2>/dev/null || true", app_process_pattern);
        system(cmd);
        snprintf(cmd, sizeof(cmd), "pkill -f \"%s\" 2>/dev/null || true", debug_process_pattern);
        system(cmd);
        snprintf(cmd, sizeof(cmd), "pkill -f \"%s\" 2>/dev/null || true", local_process_pattern);
        system(cmd);
        snprintf(cmd, sizeof(cmd), "pkill -f \"%s\" 2>/dev/null || true", release_process_pattern);
        system(cmd);
        snprintf(cmd, sizeof(cmd), "pkill -x \"OpenClaw\" 2>/dev/null || true");
        system(cmd);

        snprintf(cmd, sizeof(cmd), "pgrep -f \"%s\" >/dev/null 2>&1", app_process_pattern);
        int p1 = system(cmd) == 0;
        snprintf(cmd, sizeof(cmd), "pgrep -f \"%s\" >/dev/null 2>&1", debug_process_pattern);
        int p2 = system(cmd) == 0;
        snprintf(cmd, sizeof(cmd), "pgrep -f \"%s\" >/dev/null 2>&1", local_process_pattern);
        int p3 = system(cmd) == 0;
        snprintf(cmd, sizeof(cmd), "pgrep -f \"%s\" >/dev/null 2>&1", release_process_pattern);
        int p4 = system(cmd) == 0;
        snprintf(cmd, sizeof(cmd), "pgrep -x \"OpenClaw\" >/dev/null 2>&1");
        int p5 = system(cmd) == 0;

        if (!p1 && !p2 && !p3 && !p4 && !p5) {
            return;
        }
        usleep(300000);
    }
}

static void stop_launch_agent(void) {
    char cmd[MAX_LINE];
    snprintf(cmd, sizeof(cmd), "launchctl bootout gui/%d/ai.openclaw.mac 2>/dev/null || true", getuid());
    system(cmd);
}

static void run_step(const char *label, const char *cmd) {
    log_msg(label);
    run_cmd(cmd);
}

static void get_root_dir(void) {
    char *script_path = getenv("_SCRIPT_PATH");
    if (!script_path) {
        script_path = "/proc/self/exe";
        if (!file_exists(script_path)) {
            script_path = "./restart-mac";
        }
    }

    char real_path[MAX_PATH];
    if (realpath(script_path, real_path)) {
        char *last_slash = strrchr(real_path, '/');
        if (last_slash) *last_slash = '\0';
        char parent[MAX_PATH];
        snprintf(parent, sizeof(parent), "cd \"%s\" && pwd", real_path);
        FILE *fp = popen(parent, "r");
        if (fp) {
            if (fgets(root_dir, sizeof(root_dir), fp)) {
                trim_trailing_newline(root_dir);
            }
            pclose(fp);
        }
    }
}

static void init_paths(void) {
    char *home_env = get_env("HOME", "");
    if (strlen(home_env) > 0) {
        strncpy(home, home_env, sizeof(home) - 1);
    }

    char *tmp_env = get_env("TMPDIR", "/tmp");
    if (strlen(tmp_env) > 0) {
        strncpy(tmpdir, tmp_env, sizeof(tmpdir) - 1);
    }

    if (!root_dir[0]) get_root_dir();

    snprintf(app_process_pattern, sizeof(app_process_pattern), "OpenClaw.app/Contents/MacOS/OpenClaw");
    snprintf(debug_process_pattern, sizeof(debug_process_pattern), "%s/apps/macos/.build/debug/OpenClaw", root_dir);
    snprintf(local_process_pattern, sizeof(local_process_pattern), "%s/apps/macos/.build-local/debug/OpenClaw", root_dir);
    snprintf(release_process_pattern, sizeof(release_process_pattern), "%s/apps/macos/.build/release/OpenClaw", root_dir);
    snprintf(launch_agent, sizeof(launch_agent), "%s/Library/LaunchAgents/ai.openclaw.mac.plist", home);
    snprintf(launchagent_disable_marker, sizeof(launchagent_disable_marker), "%s/.openclaw/disable-launchagent", home);

    char hash_input[MAX_LINE];
    snprintf(hash_input, sizeof(hash_input), "%s", root_dir);
    char hash_out[65];
    snprintf(hash_out, sizeof(hash_out), "%s", "placeholder");
    // We'll compute a simple hash manually below
    unsigned long hash = 0;
    for (int i = 0; hash_input[i]; i++) {
        hash = hash * 31 + hash_input[i];
    }
    char lock_key[9];
    snprintf(lock_key, sizeof(lock_key), "%08lx", hash & 0xffffffff);
    snprintf(lock_dir, sizeof(lock_dir), "%s/openclaw-restart-%s", tmpdir, lock_key);
    snprintf(lock_pid_file, sizeof(lock_pid_file), "%s/pid", lock_dir);

    char *log_path_env = getenv("OPENCLAW_RESTART_LOG");
    if (log_path_env && strlen(log_path_env) > 0) {
        strncpy(log_path, log_path_env, sizeof(log_path) - 1);
    } else {
        strncpy(log_path, "/tmp/openclaw-restart.log", sizeof(log_path) - 1);
    }

    char *gw_wait = getenv("OPENCLAW_GATEWAY_WAIT_SECONDS");
    if (gw_wait) gateway_wait_seconds = atoi(gw_wait);

    char *app_bundle_env = getenv("OPENCLAW_APP_BUNDLE");
    if (app_bundle_env && strlen(app_bundle_env) > 0 && dir_exists(app_bundle_env)) {
        strncpy(app_bundle, app_bundle_env, sizeof(app_bundle) - 1);
    }
}

static void choose_app_bundle(void) {
    if (app_bundle[0] && dir_exists(app_bundle)) {
        return;
    }

    if (dir_exists("/Applications/OpenClaw.app")) {
        strncpy(app_bundle, "/Applications/OpenClaw.app", sizeof(app_bundle) - 1);
        return;
    }

    char dist_bundle[MAX_PATH];
    snprintf(dist_bundle, sizeof(dist_bundle), "%s/dist/OpenClaw.app", root_dir);
    if (dir_exists(dist_bundle)) {
        strncpy(app_bundle, dist_bundle, sizeof(app_bundle) - 1);
        char sparkle[MAX_PATH];
        snprintf(sparkle, sizeof(sparkle), "%s/Contents/Frameworks/Sparkle.framework", app_bundle);
        if (!dir_exists(sparkle)) {
            fail("dist/OpenClaw.app missing Sparkle after packaging");
        }
        return;
    }

    fail("App bundle not found. Set OPENCLAW_APP_BUNDLE to your installed OpenClaw.app");
}

static void parse_args(int argc, char **argv) {
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--wait") == 0 || strcmp(argv[i], "-w") == 0) {
            wait_for_lock = 1;
        } else if (strcmp(argv[i], "--no-sign") == 0) {
            no_sign = 1;
            auto_detect_signing = 0;
        } else if (strcmp(argv[i], "--sign") == 0) {
            sign = 1;
            auto_detect_signing = 0;
        } else if (strcmp(argv[i], "--attach-only") == 0) {
            attach_only = 1;
        } else if (strcmp(argv[i], "--no-attach-only") == 0) {
            attach_only = 0;
        } else if (strcmp(argv[i], "--help") == 0 || strcmp(argv[i], "-h") == 0) {
            printf("Usage: restart-mac [--wait] [--no-sign] [--sign] [--attach-only|--no-attach-only]\n");
            printf("  --wait    Wait for other restart to complete instead of exiting\n");
            printf("  --no-sign Force no code signing (fastest for development)\n");
            printf("  --sign    Force code signing (will fail if no signing key available)\n");
            printf("  --attach-only    Launch app with --attach-only (skip launchd install)\n");
            printf("  --no-attach-only Launch app without attach-only override\n");
            printf("\n");
            printf("Env:\n");
            printf("  OPENCLAW_GATEWAY_WAIT_SECONDS=0  Wait time before gateway port check (unsigned only)\n");
            printf("\n");
            printf("Unsigned recovery:\n");
            printf("  node openclaw.mjs daemon install --force --runtime node\n");
            printf("  node openclaw.mjs daemon restart\n");
            printf("\n");
            printf("Reset unsigned overrides:\n");
            printf("  rm ~/.openclaw/disable-launchagent\n");
            printf("\n");
            printf("Default behavior: Auto-detect signing keys, fallback to --no-sign if none found\n");
            exit(0);
        }
    }
}

static void run_node_gateway_port_check(void) {
    char cmd[MAX_LINE];
    snprintf(cmd, sizeof(cmd),
        "node -e '\n"
        "const fs = require(\"node:fs\");\n"
        "const path = require(\"node:path\");\n"
        "try {\n"
        "  const raw = fs.readFileSync(path.join(process.env.HOME, \".openclaw\", \"openclaw.json\"), \"utf8\");\n"
        "  const cfg = JSON.parse(raw);\n"
        "  const port = cfg && cfg.gateway && typeof cfg.gateway.port === \"number\" ? cfg.gateway.port : 18789;\n"
        "  process.stdout.write(String(port));\n"
        "} catch {\n"
        "  process.stdout.write(\"18789\");\n"
        "}\n"
        "'");
    char port_str[16];
    if (run_cmd_output(cmd, port_str, sizeof(port_str)) == 0) {
        char verify[MAX_LINE];
        snprintf(verify, sizeof(verify), "lsof -iTCP:%s -sTCP:LISTEN | head -n 5 || true", port_str);
        run_step("verify gateway port", verify);
    } else {
        run_step("verify gateway port (fallback)", "lsof -iTCP:18789 -sTCP:LISTEN | head -n 5 || true");
    }
}

static void run_gateway_install_restart(void) {
    char cmd[MAX_LINE];
    snprintf(cmd, sizeof(cmd), "cd '%s' && node openclaw.mjs daemon install --force --runtime node", root_dir);
    run_step("install gateway launch agent (unsigned)", cmd);

    snprintf(cmd, sizeof(cmd), "cd '%s' && node openclaw.mjs daemon restart", root_dir);
    run_step("restart gateway daemon (unsigned)", cmd);

    if (gateway_wait_seconds > 0) {
        char wait_cmd[MAX_LINE];
        snprintf(wait_cmd, sizeof(wait_cmd), "sleep %d", gateway_wait_seconds);
        run_step("wait for gateway (unsigned)", wait_cmd);
    }
}

static void run_show_gateway_args(void) {
    char cmd[MAX_LINE];
    snprintf(cmd, sizeof(cmd), "/usr/bin/plutil -p '%s' | head -n 40 || true", launch_agent);
    run_step("show gateway launch agent args (unsigned)", cmd);
}

int main(int argc, char **argv) {
    init_paths();
    parse_args(argc, argv);

    if (no_sign && sign) {
        fail("Cannot use --sign and --no-sign together");
    }

    mkdir_p(strdup(log_path)); // dirname
    rm_rf(log_path);

    // Redirect stdout/stderr to log file via tee
    char log_cmd[MAX_LINE];
    snprintf(log_cmd, sizeof(log_cmd), "exec > >(tee \"%s\") 2>&1", log_path);
    system(log_cmd);

    log_msg("==> Log: %s", log_path);
    if (no_sign) {
        log_msg("==> Using --no-sign (unsigned flow enabled)");
    }
    if (attach_only) {
        log_msg("==> Using --attach-only (skip launchd install)");
    }

    if (acquire_lock() != 0) {
        return 0;
    }

    atexit(cleanup_lock);

    log_msg("==> Killing existing OpenClaw instances");
    kill_all_openclaw();
    stop_launch_agent();

    char bundle_cmd[MAX_LINE];
    snprintf(bundle_cmd, sizeof(bundle_cmd), "cd '%s' && pnpm canvas:a2ui:bundle", root_dir);
    run_step("bundle canvas a2ui", bundle_cmd);

    char clean_cmd[MAX_LINE];
    snprintf(clean_cmd, sizeof(clean_cmd), "cd '%s/apps/macos' && rm -rf .build .build-swift .swiftpm 2>/dev/null || true", root_dir);
    run_step("clean build cache", clean_cmd);

    char build_cmd[MAX_LINE];
    snprintf(build_cmd, sizeof(build_cmd), "cd '%s/apps/macos' && swift build -q --product OpenClaw", root_dir);
    run_step("swift build", build_cmd);

    if (auto_detect_signing) {
        if (check_signing_keys()) {
            log_msg("==> Signing keys detected, will code sign");
            sign = 1;
        } else {
            log_msg("==> No signing keys found, will skip code signing (--no-sign)");
            no_sign = 1;
        }
    }

    if (no_sign) {
        setenv("ALLOW_ADHOC_SIGNING", "1", 1);
        setenv("SIGN_IDENTITY", "-", 1);
        mkdir_p(strdup(home)); // ensure ~/.openclaw exists
        run_step("disable launchagent writes", "touch \"~/.openclaw/disable-launchagent\"");
    } else if (sign) {
        if (!check_signing_keys()) {
            fail("No signing identity found. Use --no-sign or install a signing key.");
        }
        unsetenv("ALLOW_ADHOC_SIGNING");
        unsetenv("SIGN_IDENTITY");
    }

    char package_cmd[MAX_LINE];
    snprintf(package_cmd, sizeof(package_cmd), "cd '%s' && SKIP_TSC=${SKIP_TSC:-1} '%s/scripts/package-mac-app.sh'", root_dir, root_dir);
    run_step("package app", package_cmd);

    choose_app_bundle();

    if (!no_sign && !attach_only && file_exists(launchagent_disable_marker)) {
        run_step("clear launchagent disable marker", "rm -f \"~/.openclaw/disable-launchagent\"");
    }

    if (no_sign && !attach_only) {
        run_gateway_install_restart();
        run_node_gateway_port_check();
    }

    char open_cmd[MAX_LINE];
    if (attach_only) {
        snprintf(open_cmd, sizeof(open_cmd), "env -i HOME=\"%s\" USER=\"%s\" LOGNAME=\"%s\" TMPDIR=\"%s\" PATH=\"/usr/bin:/bin:/usr/sbin:/sbin\" LANG=\"%s\" /usr/bin/open \"%s\" --args --attach-only",
                 home, get_env("USER", ""), get_env("LOGNAME", ""), tmpdir, get_env("LANG", "en_US.UTF-8"), app_bundle);
    } else {
        snprintf(open_cmd, sizeof(open_cmd), "env -i HOME=\"%s\" USER=\"%s\" LOGNAME=\"%s\" TMPDIR=\"%s\" PATH=\"/usr/bin:/bin:/usr/sbin:/sbin\" LANG=\"%s\" /usr/bin/open \"%s\"",
                 home, get_env("USER", ""), get_env("LOGNAME", ""), tmpdir, get_env("LANG", "en_US.UTF-8"), app_bundle);
    }
    run_step("launch app", open_cmd);

    sleep(1);
    char verify_cmd[MAX_LINE];
    snprintf(verify_cmd, sizeof(verify_cmd), "pgrep -f \"%s\" >/dev/null 2>&1", app_process_pattern);
    if (system(verify_cmd) == 0) {
        log_msg("OK: OpenClaw is running.");
    } else {
        fail("App exited immediately. Check %s or Console.app (User Reports).", log_path);
    }

    if (no_sign && !attach_only) {
        run_show_gateway_args();
    }

    return 0;
}
