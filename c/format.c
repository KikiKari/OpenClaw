// abstraction-provenance: {"artifact_sha256": "a19b956147ce3f995c255e823842cdf39a1d5640a2d08caf2b1d615beb019d26", "source_sha256": "ed82b1410f121f3b1436d54099143d7010035ba702c64f21d2669fce9dd3f2ae", "target_language": "c"}
// format.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/Swabble/scripts/format.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static char *getcwd(void)
{
    char *path = malloc(4096);
    if (path == NULL) {
        return NULL;
    }
    if (getcwd(path, 4096) == NULL) {
        free(path);
        return NULL;
    }
    return path;
}

int main(int argc, char *argv[])
{
    if (argc != 2) {
        fprintf(stderr, "usage: %s <script_dir>\n", argv[0]);
        return 1;
    }

    char *root = getcwd();
    if (root == NULL) {
        fprintf(stderr, "failed to determine script directory\n");
        return 1;
    }

    char *config = malloc(strlen(root) + strlen("/.swiftformat") + 1);
    if (config == NULL) {
        free(root);
        return 1;
    }
    sprintf(config, "%s/.swiftformat", root);

    char *sources = malloc(strlen(root) + strlen("/Sources") + 1);
    if (sources == NULL) {
        free(config);
        free(root);
        return 1;
    }
    sprintf(sources, "%s/Sources", root);

    char *cmd = malloc(strlen("swiftformat --config ") + strlen(config) + strlen(sources) + 1);
    if (cmd == NULL) {
        free(sources);
        free(config);
        free(root);
        return 1;
    }
    sprintf(cmd, "swiftformat --config %s %s", config, sources);

    if (system(cmd) != 0) {
        fprintf(stderr, "swiftformat failed\n");
        return 1;
    }

    free(cmd);
    free(config);
    free(sources);
    free(root);
    return 0;
}
