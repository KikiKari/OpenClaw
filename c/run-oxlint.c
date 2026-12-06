// abstraction-provenance: {"artifact_sha256": "3a22fca521209a998a863122935fbb836d440e1dfe765e6bf1f56c57c16d6ff8", "source_sha256": "0ec4426382bc82c239305fd5999a9d77ef67a6df6875711878232fe3e680fac7", "target_language": "c"}
// run-oxlint.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-oxlint.mjs
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char *argv[]) {
    static const char script[] =
        "import { spawnSync } from 'node:child_process';\n"
        "import path from 'node:path';\n"
        "import { acquireLocalHeavyCheckLockSync, applyLocalOxlintPolicy } "
        "from './lib/local-heavy-check-runtime.mjs';\n"
        "const { args: finalArgs, env } = "
        "applyLocalOxlintPolicy(process.argv.slice(1), process.env);\n"
        "const oxlintPath = path.resolve('node_modules', '.bin', 'oxlint');\n"
        "const releaseLock = acquireLocalHeavyCheckLockSync({ "
        "cwd: process.cwd(), env, toolName: 'oxlint' });\n"
        "try {\n"
        "  const result = spawnSync(oxlintPath, finalArgs, {\n"
        "    stdio: 'inherit', env, shell: process.platform === 'win32'\n"
        "  });\n"
        "  if (result.error) throw result.error;\n"
        "  process.exitCode = result.status ?? 1;\n"
        "} finally {\n"
        "  releaseLock();\n"
        "}\n";

    char **node_argv = malloc((size_t)(argc + 4) * sizeof(*node_argv));
    if (node_argv == NULL) {
        perror("malloc");
        return 1;
    }

    node_argv[0] = (char *)"node";
    node_argv[1] = (char *)"--input-type=module";
    node_argv[2] = (char *)"-e";
    node_argv[3] = (char *)script;

    for (int i = 1; i < argc; ++i) {
        node_argv[i + 3] = argv[i];
    }
    node_argv[argc + 3] = NULL;

    execvp(node_argv[0], node_argv);

    int exit_code = (errno == ENOENT) ? 127 : 126;
    perror("node");
    free(node_argv);
    return exit_code;
}
