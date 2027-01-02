// abstraction-provenance: {"artifact_sha256": "110f2869fb833937e9140ad83d22f54375b6f6d245e8bbb563e008513c8a0065", "source_sha256": "8537e4253cc6ca148bc7b8cee5f458bfd0843576263cad8e98ca2c46fa47f2f1", "target_language": "c"}
// build-stamp.mjs — portiert nach c
// Quelle: javascript, Manager: build-stamp.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <time.h>
#include <errno.h>
#include <limits.h>
#include <sys/types.h>

#define MAX_PATH_LEN 4096
#define MAX_OUTPUT_LEN 8192

typedef struct {
    char *cwd;
    int (*spawn)(const char *cmd, const char **args, char *output, size_t *out_len);
} BuildStampParams;

static int resolve_git_head(BuildStampParams *params, char *head) {
    if (params->cwd == NULL) {
        getcwd(params->cwd, MAX_PATH_LEN);
    } else {
        strncpy(params->cwd, params->cwd, MAX_PATH_LEN - 1);
    }

    const char *cmd = "git";
    const char *args[] = {"rev-parse", "HEAD", NULL};

    size_t out_len = 0;
    char output[MAX_OUTPUT_LEN];

    if (params->spawn == NULL) {
        params->spawn = spawn;
    }

    int status = params->spawn(cmd, args, output, &out_len);

    if (status != 0 || out_len == 0) {
        return -1;
    }

    strncpy(head, output, out_len);
    head[out_len] = '\0';

    return 0;
}

static int write_build_stamp(BuildStampParams *params) {
    char cwd[MAX_PATH_LEN];
    if (params->cwd == NULL) {
        getcwd(cwd, MAX_PATH_LEN);
    } else {
        strncpy(cwd, params->cwd, MAX_PATH_LEN - 1);
    }

    const char *dist_root_path = path_join(cwd, "dist");
    const char *build_stamp_path = path_join(dist_root_path, ".buildstamp");

    char git_head[MAX_OUTPUT_LEN] = {0};
    if (resolve_git_head(params, git_head) != 0) {
        return -1;
    }

    time_t now = params->now == NULL ? time(NULL) : params->now();
    struct tm *tm_info = localtime(&now);

    char timestamp_str[64];
    strftime(timestamp_str, sizeof(timestamp_str), "%Y-%m-%dT%H:%M:%S", tm_info);

    char content[MAX_OUTPUT_LEN];
    snprintf(content, sizeof(content), "{\"builtAt\":\"%s\",\"head\":\"%s\"}\n", timestamp_str, git_head);

    if (mkdir(dist_root_path, 0755) != 0 && errno != EEXIST) {
        return -1;
    }

    FILE *fp = fopen(build_stamp_path, "w");
    if (fp == NULL) {
        return -1;
    }

    fprintf(fp, "%s", content);
    fclose(fp);

    return 0;
}

static char* path_join(const char *base, const char *path) {
    size_t base_len = strlen(base);
    size_t path_len = strlen(path);
    
    if (base_len == 0 || path_len == 0) {
        return strdup(path ? path : "");
    }

    char *result = malloc(base_len + path_len + 2);
    if (result == NULL) {
        return NULL;
    }

    result[base_len] = '/';
    memcpy(result + base_len + 1, path, path_len);
    result[base_len + path_len + 1] = '\0';

    return result;
}

int main(int argc, char *argv[]) {
    BuildStampParams params = {NULL, NULL, NULL};

    if (argc > 1) {
        params.cwd = argv[1];
    } else {
        getcwd(params.cwd, MAX_PATH_LEN);
    }

    if (write_build_stamp(&params) != 0) {
        fprintf(stderr, "Error writing build stamp\n");
        return 1;
    }

    return 0;
}
