// abstraction-provenance: {"artifact_sha256": "9e565fd6c8ecdb1a09bd4922aaeb076f14bbefb78ec6c55db4675e182526b16f", "source_sha256": "248a2b80960b11f07b45030cfd370ed9634f5f11932a90e6ca5aef7dd96c9a15", "target_language": "c"}
// test-live-build-docker.sh — portiert nach c
// Quelle: shell, Manager: test-live-build-docker.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>

#define ROOT_DIR "/path/to/root"
#define IMAGE_NAME "openclaw:local"
#define LIVE_IMAGE_NAME "openclaw:local-live"

int main(int argc, char *argv[]) {
    char *root_dir = NULL;
    char *image_name = NULL;
    char *live_image_name = NULL;
    char *skip_build_env = NULL;
    int skip_build = 0;
    int exit_code = 0;

    if (argc > 1) {
        root_dir = argv[1];
    } else {
        root_dir = "/";
    }

    if (argc > 2) {
        image_name = argv[2];
    } else {
        image_name = IMAGE_NAME;
    }

    if (argc > 3) {
        live_image_name = argv[3];
    } else {
        live_image_name = LIVE_IMAGE_NAME;
    }

    if (argc > 4) {
        skip_build_env = argv[4];
    } else {
        skip_build_env = NULL;
    }

    if (skip_build_env != NULL && strcmp(skip_build_env, "1") == 0) {
        printf("==> Reuse live-test image: %s\n", live_image_name);
        exit(0);
    }

    printf("==> Build live-test image: %s (target=build)\n", live_image_name);

    char *cmd[10];
    cmd[0] = "docker";
    cmd[1] = "build";
    cmd[2] = "--target";
    cmd[3] = "build";
    cmd[4] = "-t";
    cmd[5] = live_image_name;
    cmd[6] = "-f";
    cmd[7] = (root_dir + strlen(root_dir) + 1);
    cmd[8] = root_dir;
    cmd[9] = NULL;

    pid_t pid = fork();
    if (pid == 0) {
        execvp(cmd[0], cmd);
        exit(1);
    } else if (pid > 0) {
        waitpid(pid, &exit_code, 0);
    } else {
        perror("fork");
        exit(1);
    }

    return exit_code;
}
