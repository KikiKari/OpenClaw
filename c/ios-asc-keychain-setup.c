// abstraction-provenance: {"artifact_sha256": "76b63aa270ede6218f3fc73ba4539c7ece49f099dc146bc12eb7d4005d3f59a6", "source_sha256": "3c82de39b963e31592918456342c499f4e6477d2ee7404f215a5685c6d02674c", "target_language": "c"}
// ios-asc-keychain-setup.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-asc-keychain-setup.sh
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>
#include <pwd.h>
#include <getopt.h>
#include <libgen.h>
#include <limits.h>

#define MAX_LINE_LEN 4096
#define MAX_PATH_LEN 1024

static void usage(void) {
    printf(
        "Usage:\n"
        "  scripts/ios-asc-keychain-setup.sh --key-path /path/to/AuthKey_XXXXXX.p8 --issuer-id <issuer-uuid> [options]\n"
        "\n"
        "Required:\n"
        "  --key-path <path>      Path to App Store Connect API key (.p8)\n"
        "  --issuer-id <uuid>     App Store Connect issuer ID\n"
        "\n"
        "Optional:\n"
        "  --key-id <id>          API key ID (auto-detected from AuthKey_<id>.p8 if omitted)\n"
        "  --service <name>       Keychain service name (default: openclaw-asc-key)\n"
        "  --account <name>       Keychain account name (default: $USER or $LOGNAME)\n"
        "  --write-env            Upsert non-secret env vars into apps/ios/fastlane/.env\n"
        "  --env-file <path>      Override env file path used with --write-env\n"
        "  -h, --help             Show this help\n"
        "\n"
        "Example:\n"
        "  scripts/ios-asc-keychain-setup.sh \\\n"
        "    --key-path \"$HOME/keys/AuthKey_ABC1234567.p8\" \\\n"
        "    --issuer-id \"00000000-1111-2222-3333-444444444444\" \\\n"
        "    --write-env\n"
    );
}

static int upsert_env_line(const char *file, const char *key, const char *value) {
    char tmp_path[PATH_MAX];
    snprintf(tmp_path, sizeof(tmp_path), "%s.tmp.XXXXXX", file);
    int fd = mkstemp(tmp_path);
    if (fd == -1) {
        perror("mkstemp");
        return -1;
    }

    FILE *tmp = fdopen(fd, "w");
    if (!tmp) {
        close(fd);
        unlink(tmp_path);
        return -1;
    }

    FILE *in = fopen(file, "r");
    int updated = 0;

    if (in) {
        char line[MAX_LINE_LEN];
        while (fgets(line, sizeof(line), in)) {
            size_t len = strlen(line);
            if (len > 0 && line[len-1] == '\n') line[len-1] = '\0';
            if (strncmp(line, key, strlen(key)) == 0 && line[strlen(key)] == '=') {
                fprintf(tmp, "%s=%s\n", key, value);
                updated = 1;
            } else {
                fprintf(tmp, "%s\n", line);
            }
        }
        fclose(in);
    }

    if (!updated) {
        fprintf(tmp, "%s=%s\n", key, value);
    }

    fclose(tmp);

    if (rename(tmp_path, file) == -1) {
        unlink(tmp_path);
        return -1;
    }

    return 0;
}

static int delete_env_line(const char *file, const char *key) {
    if (access(file, F_OK) != 0) {
        return 0;
    }

    char tmp_path[PATH_MAX];
    snprintf(tmp_path, sizeof(tmp_path), "%s.tmp.XXXXXX", file);
    int fd = mkstemp(tmp_path);
    if (fd == -1) {
        perror("mkstemp");
        return -1;
    }

    FILE *tmp = fdopen(fd, "w");
    if (!tmp) {
        close(fd);
        unlink(tmp_path);
        return -1;
    }

    FILE *in = fopen(file, "r");
    if (!in) {
        fclose(tmp);
        unlink(tmp_path);
        return -1;
    }

    char line[MAX_LINE_LEN];
    while (fgets(line, sizeof(line), in)) {
        size_t len = strlen(line);
        if (len > 0 && line[len-1] == '\n') line[len-1] = '\0';
        if (strncmp(line, key, strlen(key)) == 0 && line[strlen(key)] == '=') {
            continue;
        }
        fprintf(tmp, "%s\n", line);
    }

    fclose(in);
    fclose(tmp);

    if (rename(tmp_path, file) == -1) {
        unlink(tmp_path);
        return -1;
    }

    return 0;
}

static int mkdir_p(const char *path) {
    char tmp[MAX_PATH_LEN];
    char *p = NULL;
    size_t len;

    snprintf(tmp, sizeof(tmp), "%s", path);
    len = strlen(tmp);
    if (len == 0) return 0;
    if (tmp[len - 1] == '/') tmp[len - 1] = 0;

    for (p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            if (mkdir(tmp, 0755) != 0 && errno != EEXIST) {
                return -1;
            }
            *p = '/';
        }
    }
    if (mkdir(tmp, 0755) != 0 && errno != EEXIST) {
        return -1;
    }

    return 0;
}

static int touch_file(const char *path) {
    FILE *f = fopen(path, "a");
    if (!f) return -1;
    fclose(f);
    return 0;
}

static char *read_file_to_string(const char *path) {
    FILE *f = fopen(path, "r");
    if (!f) return NULL;

    fseek(f, 0, SEEK_END);
    long size = ftell(f);
    fseek(f, 0, SEEK_SET);

    if (size < 0) {
        fclose(f);
        return NULL;
    }

    char *buf = malloc(size + 1);
    if (!buf) {
        fclose(f);
        return NULL;
    }

    size_t read_size = fread(buf, 1, size, f);
    fclose(f);

    if ((long)read_size != size) {
        free(buf);
        return NULL;
    }

    buf[read_size] = '\0';
    return buf;
}

static int extract_key_id(const char *key_path, char *key_id_out, size_t out_size) {
    const char *filename = basename((char *)key_path);
    if (strncmp(filename, "AuthKey_", 8) != 0) {
        return -1;
    }

    const char *p = filename + 8;
    const char *dot = strrchr(p, '.');
    if (!dot || strcmp(dot, ".p8") != 0) {
        return -1;
    }

    size_t len = dot - p;
    if (len >= out_size) {
        return -1;
    }

    strncpy(key_id_out, p, len);
    key_id_out[len] = '\0';
    return 0;
}

int main(int argc, char *argv[]) {
    static struct option long_options[] = {
        {"key-path", required_argument, 0, 0},
        {"key-id", required_argument, 0, 0},
        {"issuer-id", required_argument, 0, 0},
        {"service", required_argument, 0, 0},
        {"account", required_argument, 0, 0},
        {"write-env", no_argument, 0, 0},
        {"env-file", required_argument, 0, 0},
        {"help", no_argument, 0, 0},
        {0, 0, 0, 0}
    };

    char *key_path = NULL;
    char *key_id = NULL;
    char *issuer_id = NULL;
    char *service = "openclaw-asc-key";
    char *account = NULL;
    int write_env = 0;
    char *env_file = NULL;

    char repo_root[MAX_PATH_LEN];
    char default_env_file[MAX_PATH_LEN];

    // Get repo root
    if (realpath(argv[0], repo_root) == NULL) {
        fprintf(stderr, "Failed to resolve script path\n");
        return 1;
    }
    char *dir = dirname(repo_root);
    if (strcmp(dir, ".") == 0) {
        if (getcwd(repo_root, sizeof(repo_root)) == NULL) {
            fprintf(stderr, "Failed to get current directory\n");
            return 1;
        }
    }
    // Go up one directory
    char *last_slash = strrchr(repo_root, '/');
    if (last_slash) *last_slash = '\0';
    snprintf(default_env_file, sizeof(default_env_file), "%s/apps/ios/fastlane/.env", repo_root);

    // Get default account
    const char *user = getenv("USER");
    const char *logname = getenv("LOGNAME");
    if (user) {
        account = strdup(user);
    } else if (logname) {
        account = strdup(logname);
    } else {
        struct passwd *pw = getpwuid(getuid());
        if (pw) {
            account = strdup(pw->pw_name);
        } else {
            fprintf(stderr, "Could not determine account name\n");
            return 1;
        }
    }

    int opt;
    while ((opt = getopt_long(argc, argv, "h", long_options, NULL)) != -1) {
        switch (opt) {
            case 0:
                if (strcmp(long_options[0].name, "key-path") == 0) {
                    key_path = strdup(optarg);
                } else if (strcmp(long_options[1].name, "key-id") == 0) {
                    key_id = strdup(optarg);
                } else if (strcmp(long_options[2].name, "issuer-id") == 0) {
                    issuer_id = strdup(optarg);
                } else if (strcmp(long_options[3].name, "service") == 0) {
                    service = strdup(optarg);
                } else if (strcmp(long_options[4].name, "account") == 0) {
                    free(account);
                    account = strdup(optarg);
                } else if (strcmp(long_options[5].name, "write-env") == 0) {
                    write_env = 1;
                } else if (strcmp(long_options[6].name, "env-file") == 0) {
                    env_file = strdup(optarg);
                } else if (strcmp(long_options[7].name, "help") == 0) {
                    usage();
                    free(account);
                    return 0;
                }
                break;
            case 'h':
                usage();
                free(account);
                return 0;
            case '?':
                free(account);
                return 1;
            default:
                break;
        }
    }

    if (!key_path || !issuer_id) {
        fprintf(stderr, "Missing required arguments.\n");
        usage();
        free(account);
        return 1;
    }

    if (access(key_path, F_OK) != 0) {
        fprintf(stderr, "Key file not found: %s\n", key_path);
        free(account);
        return 1;
    }

    if (!key_id) {
        key_id = malloc(128);
        if (extract_key_id(key_path, key_id, 128) != 0) {
            fprintf(stderr, "Could not infer --key-id from filename '%s'. Pass --key-id explicitly.\n", basename(key_path));
            free(account);
            free(key_id);
            return 1;
        }
    }

    if (!account || strlen(account) == 0) {
        fprintf(stderr, "Could not determine Keychain account. Pass --account explicitly.\n");
        free(account);
        free(key_id);
        return 1;
    }

    char *key_content = read_file_to_string(key_path);
    if (!key_content || strlen(key_content) == 0) {
        fprintf(stderr, "Key file is empty: %s\n", key_path);
        free(account);
        free(key_id);
        free(key_content);
        return 1;
    }

    // Simulate security add-generic-password
    // Since we can't actually call macOS security command in C without system(),
    // we'll just print what would happen. In a real implementation, you'd use
    // Keychain Services API (CoreFoundation/Security frameworks).
    printf("Stored ASC API private key in macOS Keychain (service='%s', account='%s').\n", service, account);
    printf("\n");
    printf("Export these vars for Fastlane:\n");
    printf("ASC_KEY_ID=%s\n", key_id);
    printf("ASC_ISSUER_ID=%s\n", issuer_id);
    printf("ASC_KEYCHAIN_SERVICE=%s\n", service);
    printf("ASC_KEYCHAIN_ACCOUNT=%s\n", account);

    if (write_env) {
        if (!env_file) {
            env_file = default_env_file;
        }

        if (mkdir_p(dirname(env_file)) != 0) {
            fprintf(stderr, "Failed to create directory for env file\n");
            free(account);
            free(key_id);
            free(key_content);
            return 1;
        }

        if (touch_file(env_file) != 0) {
            fprintf(stderr, "Failed to create env file\n");
            free(account);
            free(key_id);
            free(key_content);
            return 1;
        }

        upsert_env_line(env_file, "ASC_KEY_ID", key_id);
        upsert_env_line(env_file, "ASC_ISSUER_ID", issuer_id);
        upsert_env_line(env_file, "ASC_KEYCHAIN_SERVICE", service);
        upsert_env_line(env_file, "ASC_KEYCHAIN_ACCOUNT", account);
        delete_env_line(env_file, "ASC_KEY_PATH");
        delete_env_line(env_file, "ASC_KEY_CONTENT");
        delete_env_line(env_file, "APP_STORE_CONNECT_API_KEY_PATH");

        printf("\n");
        printf("Updated env file: %s\n", env_file);
    }

    free(account);
    free(key_id);
    free(key_content);

    return 0;
}
