// abstraction-provenance: {"artifact_sha256": "62107d057e67d902bf87bec43d121f991d37201585fd46379936dd041eb838ec", "source_sha256": "92e4e42c094acdc50020eef437d7e6411d917a345927787d9c87ff5e7e69ae45", "target_language": "c"}
// install.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/install.sh
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static int is_readable_file(const char *path)
{
    return path != NULL && access(path, R_OK) == 0;
}

static int join_path(char *out, size_t out_size, const char *directory,
                     const char *filename)
{
    int n;

    if (directory == NULL || directory[0] == '\0')
        n = snprintf(out, out_size, "%s", filename);
    else
        n = snprintf(out, out_size, "%s/%s", directory, filename);

    return n >= 0 && (size_t)n < out_size;
}

static int find_script(const char *argv0, char *result, size_t result_size)
{
    char executable[PATH_MAX];
    char candidate[PATH_MAX];
    char *slash;

    if (is_readable_file("install.sh")) {
        if (realpath("install.sh", result) != NULL)
            return 1;
        if (snprintf(result, result_size, "%s", "install.sh") < (int)result_size)
            return 1;
    }

    if (argv0 != NULL && strchr(argv0, '/') != NULL &&
        realpath(argv0, executable) != NULL) {
        slash = strrchr(executable, '/');
        if (slash != NULL) {
            *slash = '\0';
            if (join_path(candidate, sizeof(candidate), executable, "install.sh") &&
                is_readable_file(candidate)) {
                if (realpath(candidate, result) != NULL)
                    return 1;
                if (snprintf(result, result_size, "%s", candidate) < (int)result_size)
                    return 1;
            }
        }
    }

    if (realpath(__FILE__, executable) != NULL) {
        slash = strrchr(executable, '/');
        if (slash != NULL) {
            *slash = '\0';
            if (join_path(candidate, sizeof(candidate), executable, "install.sh") &&
                is_readable_file(candidate)) {
                if (realpath(candidate, result) != NULL)
                    return 1;
                if (snprintf(result, result_size, "%s", candidate) < (int)result_size)
                    return 1;
            }
        }
    }

    return 0;
}

int main(int argc, char **argv)
{
    char script[PATH_MAX];
    char **bash_argv;
    int i;

    if (!find_script(argc > 0 ? argv[0] : NULL, script, sizeof(script))) {
        fprintf(stderr, "Cannot find readable install.sh\n");
        return 127;
    }

    bash_argv = calloc((size_t)argc + 2, sizeof(*bash_argv));
    if (bash_argv == NULL) {
        fprintf(stderr, "Cannot allocate memory: %s\n", strerror(errno));
        return 125;
    }

    bash_argv[0] = (char *)"bash";
    bash_argv[1] = script;
    for (i = 1; i < argc; ++i)
        bash_argv[i + 1] = argv[i];
    bash_argv[argc + 1] = NULL;

    execv("/bin/bash", bash_argv);
    execvp("bash", bash_argv);

    fprintf(stderr, "Cannot execute bash: %s\n", strerror(errno));
    free(bash_argv);
    return 127;
}
