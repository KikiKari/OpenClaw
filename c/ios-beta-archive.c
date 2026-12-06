// abstraction-provenance: {"artifact_sha256": "45c2b869e6f110498ef79e9cee50764025fb689d19408203c8d843e6dd4709b9", "source_sha256": "2cdcdc862375b173b06398d139b611f6f002e0435191f56d26d3e48a3cef02cf", "target_language": "c"}
// ios-beta-archive.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-beta-archive.sh
// Erzeugt: 2026-12-06 durch ABSTRACTIONS_MANAGER.py

#include <errno.h>
#include <libgen.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static const char *const APP_RELATIVE_DIR = "/apps/ios";
static const char *const BUILD_NUMBER_ENV = "IOS_BETA_BUILD_NUMBER";
static const char *const FASTLANE_TOOL = "fastlane";
static const char *const FASTLANE_ARGS[] = { "fastlane", "ios", "beta_archive", NULL };

static void usage(void)
{
    fputs(
        "Usage:\n"
        "  scripts/ios-beta-archive.sh [--build-number 7]\n"
        "\n"
        "Archives and exports a beta-release IPA locally without uploading.\n",
        stdout);
}

/* Equivalent of ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)" */
static char *root_dir(const char *argv0)
{
    char *argv0_copy = strdup(argv0 != NULL ? argv0 : ".");
    if (argv0_copy == NULL) {
        return NULL;
    }

    char *dir = dirname(argv0_copy);

    size_t parent_len = strlen(dir) + strlen("/..") + 1;
    char *parent = malloc(parent_len);
    if (parent == NULL) {
        free(argv0_copy);
        return NULL;
    }
    snprintf(parent, parent_len, "%s/..", dir);
    free(argv0_copy);

    char *canonical = realpath(parent, NULL);
    free(parent);
    return canonical;
}

int main(int argc, char *argv[])
{
    /* BUILD_NUMBER="${IOS_BETA_BUILD_NUMBER:-}" */
    const char *env_value = getenv(BUILD_NUMBER_ENV);
    const char *build_number = (env_value != NULL) ? env_value : "";

    int argi = 1;
    while (argi < argc) {
        const char *arg = argv[argi];

        if (strcmp(arg, "--") == 0) {
            argi++;
        } else if (strcmp(arg, "--build-number") == 0) {
            if (argi + 1 < argc) {
                build_number = argv[argi + 1];
                argi += 2;
            } else {
                /* shift fails, set -e terminates */
                exit(1);
            }
        } else if (strcmp(arg, "-h") == 0 || strcmp(arg, "--help") == 0) {
            usage();
            exit(0);
        } else {
            fprintf(stderr, "Unknown argument: %s\n", arg);
            usage();
            exit(1);
        }
    }

    char *root = root_dir(argc > 0 ? argv[0] : NULL);
    if (root == NULL) {
        exit(1);
    }

    /* cd "${ROOT_DIR}/apps/ios" */
    size_t app_dir_len = strlen(root) + strlen(APP_RELATIVE_DIR) + 1;
    char *app_dir = malloc(app_dir_len);
    if (app_dir == NULL) {
        free(root);
        exit(1);
    }
    snprintf(app_dir, app_dir_len, "%s%s", root);
    free(root);

    if (chdir(app_dir) != 0) {
        fprintf(stderr, "cd: %s: %s\n", app_dir, strerror(errno));
        free(app_dir);
        exit(1);
    }
    free(app_dir);

    /* IOS_BETA_BUILD_NUMBER="${BUILD_NUMBER}" fastlane ios beta_archive */
    if (setenv(BUILD_NUMBER_ENV, build_number, 1) != 0) {
        fprintf(stderr, "%s: %s\n", BUILD_NUMBER_ENV, strerror(errno));
        exit(1);
    }

    execvp(FASTLANE_TOOL, (char *const *)(void *)FASTLANE_ARGS);

    fprintf(stderr, "%s: %s: %s\n", FASTLANE_TOOL, FASTLANE_TOOL, strerror(errno));
    exit(errno == ENOENT ? 127 : 126);
}
