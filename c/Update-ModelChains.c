// abstraction-provenance: {"artifact_sha256": "5ab4af003ce1c1752bd69ca1de6a5602320de60feb1a44c2b0ee60b02c88745c", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "c"}
// Update-ModelChains.ps1 — portiert nach c
// Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <errno.h>
#include <ctype.h>
#include <time.h>

#define MAX_PATH_LEN 4096
#define MAX_LINE_LEN 8192
#define MAX_CONTAINERS 2
#define MAX_FILES 1024

typedef struct {
    char name[256];
    char image[256];
    char python[256];
    int running;
    char mounts[MAX_FILES][MAX_PATH_LEN]; // destinations only
    int mount_count;
} ContainerInfo;

typedef struct {
    char path[MAX_PATH_LEN];
    char backup[MAX_PATH_LEN];
    int uid;
    int gid;
    int mode;
} FileUpdate;

static const char *revision = "b75cb5653e29c7af7532473274d024e3f095a616";
static const char *expected_sha256 = "ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea";
static const char *local_appdata = NULL;
static char directory[MAX_PATH_LEN];
static char updater_path[MAX_PATH_LEN];

// Helper: get LOCALAPPDATA
static const char *get_localappdata(void) {
    const char *val = getenv("LOCALAPPDATA");
    if (!val) {
        fprintf(stderr, "Error: LOCALAPPDATA environment variable not set.\n");
        exit(EXIT_FAILURE);
    }
    return val;
}

// Helper: join paths
static void join_path(char *dest, size_t size, const char *p1, const char *p2) {
    snprintf(dest, size, "%s/%s", p1, p2);
    // Ensure trailing slash is removed for p2 if needed
    size_t len = strlen(dest);
    if (len > 0 && dest[len - 1] == '/') dest[len - 1] = '\0';
}

// Helper: create directory recursively (simplified)
static int mkdir_p(const char *path) {
    char tmp[MAX_PATH_LEN];
    char *p = NULL;
    size_t len;

    snprintf(tmp, sizeof(tmp), "%s", path);
    len = strlen(tmp);
    if (len > 0 && tmp[len - 1] == '/') tmp[len - 1] = 0;

    for (p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            if (mkdir(tmp, 0755) != 0 && errno != EEXIST) return -1;
            *p = '/';
        }
    }
    if (mkdir(tmp, 0755) != 0 && errno != EEXIST) return -1;
    return 0;
}

// Helper: execute command and capture output
static int run_command(const char *cmd, char *output, size_t output_size) {
    FILE *fp = popen(cmd, "r");
    if (!fp) {
        fprintf(stderr, "Error running command: %s\n", cmd);
        return -1;
    }
    if (output) {
        size_t n = fread(output, 1, output_size - 1, fp);
        output[n] = '\0';
        // Trim trailing newline
        while (n > 0 && (output[n - 1] == '\n' || output[n - 1] == '\r')) {
            output[--n] = '\0';
        }
    }
    int status = pclose(fp);
    if (status == -1) {
        fprintf(stderr, "Error waiting for command: %s\n", cmd);
        return -1;
    }
    return WEXITSTATUS(status);
}

// Helper: run command and ignore output
static int run_command_quiet(const char *cmd) {
    return run_command(cmd, NULL, 0);
}

// Helper: compute SHA256 of file (Linux: use sha256sum)
static int get_file_sha256(const char *path, char *hash_out, size_t hash_size) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "sha256sum '%s' 2>/dev/null | cut -d' ' -f1", path);
    char hash[MAX_LINE_LEN];
    int ret = run_command(cmd, hash, sizeof(hash));
    if (ret != 0 || strlen(hash) != 64) {
        fprintf(stderr, "Error computing SHA256 for %s\n", path);
        return -1;
    }
    // Convert to lowercase
    for (size_t i = 0; i < strlen(hash); i++) {
        hash[i] = tolower((unsigned char)hash[i]);
    }
    strncpy(hash_out, hash, hash_size - 1);
    hash_out[hash_size - 1] = '\0';
    return 0;
}

// Helper: download file using curl
static int download_file(const char *url, const char *dest) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "curl -sSfL '%s' -o '%s'", url, dest);
    return run_command_quiet(cmd);
}

// Helper: parse JSON-like "State.Running" (very simplified)
static int parse_running(const char *json) {
    // Look for "Running":true or "Running":false
    const char *p = strstr(json, "\"Running\"");
    if (!p) return -1;
    p = strchr(p, ':');
    if (!p) return -1;
    p++;
    while (*p && isspace(*p)) p++;
    if (strncmp(p, "true", 4) == 0) return 1;
    if (strncmp(p, "false", 5) == 0) return 0;
    return -1;
}

// Helper: extract image name from inspect JSON
static int extract_image(const char *json, char *image_out, size_t size) {
    const char *p = strstr(json, "\"Image\"");
    if (!p) return -1;
    p = strchr(p, ':');
    if (!p) return -1;
    p++;
    while (*p && isspace(*p)) p++;
    if (*p != '"') return -1;
    p++;
    const char *end = strchr(p, '"');
    if (!end) return -1;
    size_t len = end - p;
    if (len >= size) len = size - 1;
    strncpy(image_out, p, len);
    image_out[len] = '\0';
    return 0;
}

// Helper: extract python path from inspect JSON (simplified)
static int extract_python(const char *json, char *python_out, size_t size) {
    // Not used directly; we call docker exec to find python
    return -1;
}

// Helper: get mounts destinations from inspect JSON
static int extract_mounts(const char *json, char mounts[][MAX_PATH_LEN], int *count) {
    const char *p = strstr(json, "\"Mounts\"");
    if (!p) return -1;
    p = strchr(p, '[');
    if (!p) return -1;
    *count = 0;
    while (*p && *count < MAX_FILES) {
        p = strchr(p, '"');
        if (!p) break;
        p++;
        const char *end = strchr(p, '"');
        if (!end) break;
        // Skip until "Destination"
        const char *dest = strstr(p, "\"Destination\"");
        if (!dest || dest > end) {
            p = end + 1;
            continue;
        }
        // Extract destination value
        dest = strchr(dest, ':');
        if (!dest) break;
        dest++;
        while (*dest && isspace(*dest)) dest++;
        if (*dest != '"') break;
        dest++;
        const char *dest_end = strchr(dest, '"');
        if (!dest_end) break;
        size_t len = dest_end - dest;
        if (len >= MAX_PATH_LEN) len = MAX_PATH_LEN - 1;
        strncpy(mounts[*count], dest, len);
        mounts[*count][len] = '\0';
        (*count)++;
        p = dest_end + 1;
    }
    return 0;
}

// Helper: run docker inspect and parse
static int docker_inspect(const char *name, char *output, size_t size) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "docker inspect '%s'", name);
    return run_command(cmd, output, size);
}

// Helper: run docker exec to find python
static int docker_find_python(const char *name, char *python_out, size_t size) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "docker exec '%s' sh -c 'command -v python3 || command -v python'", name);
    return run_command(cmd, python_out, size);
}

// Helper: run docker cp
static int docker_cp(const char *src, const char *dst) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "docker cp '%s' '%s'", src, dst);
    return run_command_quiet(cmd);
}

// Helper: run docker exec
static int docker_exec(const char *name, const char *user, const char *cmd, char *output, size_t size) {
    char full_cmd[MAX_LINE_LEN];
    snprintf(full_cmd, sizeof(full_cmd), "docker exec --user %s '%s' %s", user, name, cmd);
    return run_command(full_cmd, output, size);
}

// Helper: run docker build
static int docker_build(const char *tag, const char *context) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "docker build --pull=false --tag '%s' '%s'", tag, context);
    return run_command_quiet(cmd);
}

// Helper: run docker restart
static int docker_restart(const char *name) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "docker restart --timeout 30 '%s'", name);
    return run_command_quiet(cmd);
}

// Helper: write lines to file
static int write_lines_to_file(const char *path, char *lines[], int count) {
    FILE *fp = fopen(path, "w");
    if (!fp) {
        perror("fopen");
        return -1;
    }
    for (int i = 0; i < count; i++) {
        fprintf(fp, "%s\n", lines[i]);
    }
    fclose(fp);
    return 0;
}

// Helper: read file content
static char *read_file(const char *path) {
    FILE *fp = fopen(path, "r");
    if (!fp) return NULL;
    fseek(fp, 0, SEEK_END);
    long size = ftell(fp);
    fseek(fp, 0, SEEK_SET);
    char *buf = malloc(size + 1);
    if (!buf) {
        fclose(fp);
        return NULL;
    }
    size_t n = fread(buf, 1, size, fp);
    buf[n] = '\0';
    fclose(fp);
    return buf;
}

// Helper: trim whitespace
static char *trim(char *str) {
    while (isspace((unsigned char)*str)) str++;
    if (*str == 0) return str;
    char *end = str + strlen(str) - 1;
    while (end > str && isspace((unsigned char)*end)) end--;
    end[1] = '\0';
    return str;
}

int main(void) {
    // Get LOCALAPPDATA
    local_appdata = get_localappdata();
    join_path(directory, sizeof(directory), local_appdata, "AbstractionManager/model-chains");
    if (mkdir_p(directory) != 0) {
        fprintf(stderr, "Error creating directory: %s\n", directory);
        return EXIT_FAILURE;
    }

    // Download updater
    char url[MAX_LINE_LEN];
    snprintf(url, sizeof(url), "https://raw.githubusercontent.com/KikiKari/OpenClaw/%s/abstraction-manager/container/update-model-chains.py", revision);
    join_path(updater_path, sizeof(updater_path), directory, "update-model-chains.py");
    if (download_file(url, updater_path) != 0) {
        fprintf(stderr, "Error downloading updater script.\n");
        return EXIT_FAILURE;
    }

    // Verify checksum
    char actual_sha256[65];
    if (get_file_sha256(updater_path, actual_sha256, sizeof(actual_sha256)) != 0) {
        fprintf(stderr, "Error computing checksum.\n");
        return EXIT_FAILURE;
    }
    if (strcmp(actual_sha256, expected_sha256) != 0) {
        fprintf(stderr, "Updater checksum mismatch.\n");
        return EXIT_FAILURE;
    }

    // Containers to update
    const char *targets[] = {"openclaw-node", "abstractions-manager"};
    ContainerInfo containers[MAX_CONTAINERS];
    int container_count = 0;

    // First pass: validate containers
    for (int i = 0; i < 2; i++) {
        const char *name = targets[i];
        char inspect_json[MAX_LINE_LEN * 10];
        if (docker_inspect(name, inspect_json, sizeof(inspect_json)) != 0) {
            fprintf(stderr, "Error inspecting container: %s\n", name);
            return EXIT_FAILURE;
        }

        int running = parse_running(inspect_json);
        if (running != 1) {
            fprintf(stderr, "%s is not running. Start the existing container and rerun.\n", name);
            return EXIT_FAILURE;
        }

        char python[MAX_PATH_LEN];
        if (docker_find_python(name, python, sizeof(python)) != 0 || strlen(python) == 0) {
            fprintf(stderr, "No Python in %s; nothing has been changed.\n", name);
            return EXIT_FAILURE;
        }
        trim(python);

        char image[MAX_PATH_LEN];
        if (extract_image(inspect_json, image, sizeof(image)) != 0) {
            fprintf(stderr, "Could not extract image for %s.\n", name);
            return EXIT_FAILURE;
        }

        int mount_count = 0;
        extract_mounts(inspect_json, containers[i].mounts, &mount_count);
        containers[i].mount_count = mount_count;

        strncpy(containers[i].name, name, sizeof(containers[i].name) - 1);
        strncpy(containers[i].image, image, sizeof(containers[i].image) - 1);
        strncpy(containers[i].python, python, sizeof(containers[i].python) - 1);
        containers[i].running = 1;

        // Copy updater to container
        char src[MAX_LINE_LEN], dst[MAX_LINE_LEN];
        snprintf(src, sizeof(src), "%s", updater_path);
        snprintf(dst, sizeof(dst), "%s:/tmp/update-model-chains.py", name);
        if (docker_cp(src, dst) != 0) {
            fprintf(stderr, "Error copying updater to %s.\n", name);
            return EXIT_FAILURE;
        }

        // Validate container
        char cmd[MAX_LINE_LEN];
        snprintf(cmd, sizeof(cmd), "%s /tmp/update-model-chains.py", containers[i].python);
        char output[MAX_LINE_LEN * 10];
        int ret = docker_exec(name, "0", cmd, output, sizeof(output));
        if (ret != 0) {
            fprintf(stderr, "Validation failed for %s.\n", name);
            return EXIT_FAILURE;
        }
        printf("%s\n", output);
        container_count++;
    }

    // Second pass: apply updates
    for (int i = 0; i < container_count; i++) {
        ContainerInfo *c = &containers[i];
        char cmd[MAX_LINE_LEN];
        snprintf(cmd, sizeof(cmd), "%s /tmp/update-model-chains.py --apply", c->python);
        char output[MAX_LINE_LEN * 10];
        int ret = docker_exec(c->name, "0", cmd, output, sizeof(output));
        if (ret != 0) {
            fprintf(stderr, "Apply failed for %s.\n", c->name);
            return EXIT_FAILURE;
        }
        printf("%s\n", output);

        // Copy report
        char report_path[MAX_PATH_LEN];
        join_path(report_path, sizeof(report_path), directory, c->name);
        strcat(report_path, "-models.json");
        char src_report[MAX_LINE_LEN];
        snprintf(src_report, sizeof(src_report), "%s:/tmp/abstraction-model-update.json", c->name);
        if (docker_cp(src_report, report_path) != 0) {
            fprintf(stderr, "Error copying report from %s.\n", c->name);
            return EXIT_FAILURE;
        }

        // Parse report (simplified: assume JSON array of objects with path, backup, uid, gid, mode)
        char *report_content = read_file(report_path);
        if (!report_content) {
            fprintf(stderr, "Could not read report: %s\n", report_path);
            return EXIT_FAILURE;
        }

        // Build build directory
        char build_dir[MAX_PATH_LEN];
        join_path(build_dir, sizeof(build_dir), directory, c->name);
        strcat(build_dir, "-image");
        if (mkdir_p(build_dir) != 0) {
            fprintf(stderr, "Error creating build directory: %s\n", build_dir);
            free(report_content);
            return EXIT_FAILURE;
        }

        // Parse JSON manually (very simplified)
        // We'll extract entries like: {"path":"...", "backup":"...", "uid":..., "gid":..., "mode":...}
        FileUpdate files[MAX_FILES];
        int file_count = 0;

        char *p = report_content;
        while ((p = strstr(p, "{")) != NULL) {
            if (file_count >= MAX_FILES) break;
            FileUpdate *f = &files[file_count];
            p++;
            // Extract path
            char *path_key = strstr(p, "\"path\"");
            if (!path_key) break;
            path_key = strchr(path_key, ':');
            if (!path_key) break;
            path_key++;
            while (*path_key && isspace(*path_key)) path_key++;
            if (*path_key != '"') break;
            path_key++;
            char *path_end = strchr(path_key, '"');
            if (!path_end) break;
            size_t len = path_end - path_key;
            if (len >= MAX_PATH_LEN) len = MAX_PATH_LEN - 1;
            strncpy(f->path, path_key, len);
            f->path[len] = '\0';

            // Extract backup
            char *backup_key = strstr(path_end, "\"backup\"");
            if (backup_key) {
                backup_key = strchr(backup_key, ':');
                if (backup_key) {
                    backup_key++;
                    while (*backup_key && isspace(*backup_key)) backup_key++;
                    if (*backup_key == '"') {
                        backup_key++;
                        char *backup_end = strchr(backup_key, '"');
                        if (backup_end) {
                            len = backup_end - backup_key;
                            if (len >= MAX_PATH_LEN) len = MAX_PATH_LEN - 1;
                            strncpy(f->backup, backup_key, len);
                            f->backup[len] = '\0';
                        }
                    }
                }
            }

            // Extract uid, gid, mode (simplified: assume integers)
            char *uid_key = strstr(path_end, "\"uid\"");
            if (uid_key) {
                uid_key = strchr(uid_key, ':');
                if (uid_key) {
                    uid_key++;
                    while (*uid_key && isspace(*uid_key)) uid_key++;
                    f->uid = atoi(uid_key);
                }
            }
            char *gid_key = strstr(path_end, "\"gid\"");
            if (gid_key) {
                gid_key = strchr(gid_key, ':');
                if (gid_key) {
                    gid_key++;
                    while (*gid_key && isspace(*gid_key)) gid_key++;
                    f->gid = atoi(gid_key);
                }
            }
            char *mode_key = strstr(path_end, "\"mode\"");
            if (mode_key) {
                mode_key = strchr(mode_key, ':');
                if (mode_key) {
                    mode_key++;
                    while (*mode_key && isspace(*mode_key)) mode_key++;
                    f->mode = atoi(mode_key);
                }
            }

            file_count++;
            p = path_end + 1;
        }
        free(report_content);

        // Build Dockerfile
        char dockerfile_lines[MAX_FILES + 10][MAX_LINE_LEN];
        int line_count = 0;
        snprintf(dockerfile_lines[line_count++], MAX_LINE_LEN, "FROM %s", c->image);

        for (int j = 0; j < file_count; j++) {
            FileUpdate *f = &files[j];
            if (strlen(f->backup) > 0) {
                char backup_path[MAX_PATH_LEN];
                char backup_name[MAX_PATH_LEN];
                snprintf(backup_name, sizeof(backup_name), "%s-backup-%d.py", c->name, j);
                join_path(backup_path, sizeof(backup_path), directory, backup_name);
                char src[MAX_LINE_LEN];
                snprintf(src, sizeof(src), "%s:%s", c->name, f->backup);
                if (docker_cp(src, backup_path) != 0) {
                    fprintf(stderr, "Error copying backup for %s.\n", c->name);
                    return EXIT_FAILURE;
                }
            }

            // Check if path is mounted
            int mounted = 0;
            for (int k = 0; k < c->mount_count; k++) {
                const char *dest = c->mounts[k];
                size_t dest_len = strlen(dest);
                if (strcmp(f->path, dest) == 0 ||
                    (strlen(f->path) >= dest_len &&
                     strncmp(f->path, dest, dest_len) == 0 &&
                     (f->path[dest_len] == '/' || f->path[dest_len] == '\0'))) {
                    mounted = 1;
                    break;
                }
            }

            if (!mounted) {
                char local_name[MAX_PATH_LEN];
                snprintf(local_name, sizeof(local_name), "model-%d.py", j);
                char local_path[MAX_PATH_LEN];
                join_path(local_path, sizeof(local_path), build_dir, local_name);
                char src[MAX_LINE_LEN];
                snprintf(src, sizeof(src), "%s:%s", c->name, f->path);
                if (docker_cp(src, local_path) != 0) {
                    fprintf(stderr, "Error copying file %s from %s.\n", f->path, c->name);
                    return EXIT_FAILURE;
                }
                // Add COPY line
                char copy_line[MAX_LINE_LEN];
                snprintf(copy_line, sizeof(copy_line),
                         "COPY --chown=%d:%d --chmod=%o %s %s",
                         f->uid, f->gid, f->mode, local_name, f->path);
                strncpy(dockerfile_lines[line_count++], copy_line, MAX_LINE_LEN - 1);
            }
        }

        if (line_count > 1) {
            char image_tag[MAX_LINE_LEN];
            snprintf(image_tag, sizeof(image_tag), "local/%s:model-chains-%.12s", c->name, expected_sha256);
            char dockerfile_path[MAX_PATH_LEN];
            join_path(dockerfile_path, sizeof(dockerfile_path), build_dir, "Dockerfile");
            if (write_lines_to_file(dockerfile_path, dockerfile_lines, line_count) != 0) {
                fprintf(stderr, "Error writing Dockerfile.\n");
                return EXIT_FAILURE;
            }
            if (docker_build(image_tag, build_dir) != 0) {
                fprintf(stderr, "Error building image %s.\n", image_tag);
                return EXIT_FAILURE;
            }
            printf("Image for future recreation: %s\n", image_tag);
            printf("Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.\n");
        }

        // Recheck before restart
        snprintf(cmd, sizeof(cmd), "%s /tmp/update-model-chains.py --idle", c->python);
        ret = docker_exec(c->name, "0", cmd, NULL, 0);
        if (ret == 0) {
            if (docker_restart(c->name) != 0) {
                fprintf(stderr, "Error restarting %s.\n", c->name);
                return EXIT_FAILURE;
            }
        } else if (ret == 3) {
            printf("%s has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.\n", c->name);
        } else {
            fprintf(stderr, "Could not recheck %s before restart.\n", c->name);
            return EXIT_FAILURE;
        }

        // Final validation
        snprintf(cmd, sizeof(cmd), "%s /tmp/update-model-chains.py", c->python);
        ret = docker_exec(c->name, "0", cmd, output, sizeof(output));
        if (ret != 0) {
            fprintf(stderr, "Final validation failed for %s.\n", c->name);
            return EXIT_FAILURE;
        }
        printf("%s\n", output);
    }

    // Smoke tests
    for (int i = 0; i < container_count; i++) {
        ContainerInfo *c = &containers[i];
        char cmd[MAX_LINE_LEN];
        snprintf(cmd, sizeof(cmd), "%s /tmp/update-model-chains.py --smoke", c->python);
        char output[MAX_LINE_LEN * 10];
        int ret = docker_exec(c->name, "0", cmd, output, sizeof(output));
        if (ret != 0) {
            fprintf(stderr, "Smoke test failed for %s.\n", c->name);
            return EXIT_FAILURE;
        }
        printf("%s\n", output);
    }

    printf("Reports: %s\n", directory);
    printf("No model weights were removed. The Windows Companion app was not modified.\n");

    return EXIT_SUCCESS;
}
