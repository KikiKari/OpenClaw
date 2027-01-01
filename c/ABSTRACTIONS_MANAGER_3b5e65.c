// abstraction-provenance: {"artifact_sha256": "29ae9604f3daa4492d988a30677e8f56c6b0c526289c385444a428cefb95aa6e", "source_sha256": "3b5e65b26936cd931c3e8b98b8ba8704ecbedfe534c2e82de9ada01f4214546d", "target_language": "c"}
// ABSTRACTIONS_MANAGER.py — portiert nach c
// Quelle: python, Manager: ABSTRACTIONS_MANAGER.py
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static int lesbar(const char *pfad)
{
    return pfad != NULL && access(pfad, R_OK) == 0;
}

static char *neben_datei(const char *pfad, const char *name)
{
    const char *trennzeichen;
    size_t laenge;
    char *ergebnis;

    if (pfad == NULL || *pfad == '\0')
        return NULL;

    trennzeichen = strrchr(pfad, '/');
    if (trennzeichen == NULL)
        return NULL;

    laenge = (size_t)(trennzeichen - pfad) + 1;
    ergebnis = malloc(laenge + strlen(name) + 1);
    if (ergebnis == NULL)
        return NULL;

    memcpy(ergebnis, pfad, laenge);
    strcpy(ergebnis + laenge, name);
    return ergebnis;
}

static char *programm_pfad(const char *argv0)
{
    char puffer[PATH_MAX + 1];
    ssize_t laenge;

#if defined(__linux__)
    laenge = readlink("/proc/self/exe", puffer, PATH_MAX);
    if (laenge >= 0) {
        puffer[laenge] = '\0';
        return strdup(puffer);
    }
#endif

    if (argv0 != NULL && strchr(argv0, '/') != NULL) {
        if (realpath(argv0, puffer) != NULL)
            return strdup(puffer);
    }

    return NULL;
}

static char *skript_finden(const char *argv0)
{
    const char *override = getenv("ABSTRACTIONS_MANAGER_PY");
    const char *name = "ABSTRACTIONS_MANAGER.py";
    char *exe;
    char *pfad;

    if (override != NULL && *override != '\0')
        return lesbar(override) ? strdup(override) : NULL;

    exe = programm_pfad(argv0);
    pfad = neben_datei(exe, name);
    free(exe);

    if (lesbar(pfad))
        return pfad;
    free(pfad);

    if (lesbar(name))
        return strdup(name);

    return NULL;
}

int main(int argc, char **argv)
{
    char *skript = skript_finden(argc > 0 ? argv[0] : NULL);
    char **argumente;
    int i;

    if (skript == NULL) {
        fprintf(stderr,
                "ABSTRACTIONS_MANAGER.py wurde nicht gefunden. "
                "Lege es neben dieses Programm, ins Arbeitsverzeichnis "
                "oder setze ABSTRACTIONS_MANAGER_PY.\n");
        return 2;
    }

    argumente = calloc((size_t)argc + 2, sizeof(*argumente));
    if (argumente == NULL) {
        perror("Argumente");
        free(skript);
        return 2;
    }

    argumente[0] = (char *)"python3";
    argumente[1] = skript;
    for (i = 1; i < argc; ++i)
        argumente[i + 1] = argv[i];

    execvp(argumente[0], argumente);

    fprintf(stderr, "python3 konnte nicht gestartet werden: %s\n",
            strerror(errno));
    free(argumente);
    free(skript);
    return errno == ENOENT ? 127 : 126;
}
