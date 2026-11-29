// abstraction-provenance: {"artifact_sha256": "fbbb4425516856a337926aa5be177e1da5302c194ead83f244796082b946d219", "source_sha256": "b339455e9e618c836ccf2e3732e4fec9897f079730d8814eadb716e2459df453", "target_language": "c"}
// frame.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:skills/video-frames/scripts/frame.sh
// auch in: OpenClaw@gateway2:skills/video-frames/scripts/frame.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>

void usage() {
    fprintf(stderr, "Usage:\n");
    fprintf(stderr, "  frame <video-file> [--time HH:MM:SS] [--index N] --out /path/to/frame.jpg\n\n");
    fprintf(stderr, "Examples:\n");
    fprintf(stderr, "  frame video.mp4 --out /tmp/frame.jpg\n");
    fprintf(stderr, "  frame video.mp4 --time 00:00:10 --out /tmp/frame-10s.jpg\n");
    fprintf(stderr, "  frame video.mp4 --index 0 --out /tmp/frame0.png\n");
    exit(2);
}

int file_exists(const char *filename) {
    struct stat buffer;
    return (stat(filename, &buffer) == 0);
}

int main(int argc, char *argv[]) {
    if (argc < 2 || strcmp(argv[1], "-h") == 0 || strcmp(argv[1], "--help") == 0) {
        usage();
    }

    const char *in = argv[1];
    const char *time = NULL;
    const char *index = NULL;
    const char *out = NULL;

    int i = 2;
    while (i < argc) {
        if (strcmp(argv[i], "--time") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Missing value for --time\n");
                usage();
            }
            time = argv[i + 1];
            i += 2;
        } else if (strcmp(argv[i], "--index") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Missing value for --index\n");
                usage();
            }
            index = argv[i + 1];
            i += 2;
        } else if (strcmp(argv[i], "--out") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Missing value for --out\n");
                usage();
            }
            out = argv[i + 1];
            i += 2;
        } else {
            fprintf(stderr, "Unknown arg: %s\n", argv[i]);
            usage();
        }
    }

    if (!file_exists(in)) {
        fprintf(stderr, "File not found: %s\n", in);
        exit(1);
    }

    if (out == NULL || strlen(out) == 0) {
        fprintf(stderr, "Missing --out\n");
        usage();
    }

    // Create directory for output file
    char *out_copy = strdup(out);
    char *dir = dirname(out_copy);
    mkdir(dir, 0755);
    free(out_copy);

    char command[4096];
    int result;

    if (index != NULL && strlen(index) > 0) {
        snprintf(command, sizeof(command),
                 "ffmpeg -hide_banner -loglevel error -y "
                 "-i \"%s\" "
                 "-vf \"select=eq(n\\,%s)\" "
                 "-vframes 1 "
                 "\"%s\"", in, index, out);
        result = system(command);
    } else if (time != NULL && strlen(time) > 0) {
        snprintf(command, sizeof(command),
                 "ffmpeg -hide_banner -loglevel error -y "
                 "-ss \"%s\" "
                 "-i \"%s\" "
                 "-frames:v 1 "
                 "\"%s\"", time, in, out);
        result = system(command);
    } else {
        snprintf(command, sizeof(command),
                 "ffmpeg -hide_banner -loglevel error -y "
                 "-i \"%s\" "
                 "-vf \"select=eq(n\\,0)\" "
                 "-vframes 1 "
                 "\"%s\"", in, out);
        result = system(command);
    }

    if (result != 0) {
        fprintf(stderr, "ffmpeg failed\n");
        exit(1);
    }

    printf("%s\n", out);
    return 0;
}
