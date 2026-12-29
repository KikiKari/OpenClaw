// abstraction-provenance: {"artifact_sha256": "5d8879d99ab561a738c7f092dc73776c46b79ff210e1575cf4610bda8fc25579", "source_sha256": "5425378c778f4ef6ac0e8404ecffe774c2d3aea6bad539b4fd772554e566f469", "target_language": "cpp"}
// run-tsgo.mjs — portiert nach cpp
// Quelle: javascript, /home/openclaw/.openclaw/workspace/skills/github-clones/openclaw/scripts/run-tsgo.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#ifdef _WIN32
#include <process.h>
#else
#include <unistd.h>
#endif

int main(int argc, char* argv[]) {
    const char* script = R"JS(
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

const {
  acquireLocalHeavyCheckLockSync,
  applyLocalTsgoPolicy,
} = await import(
  pathToFileURL(path.resolve("lib", "local-heavy-check-runtime.mjs")).href
);

const { args: finalArgs, env } = applyLocalTsgoPolicy(
  process.argv.slice(1),
  process.env
);

const tsgoPath = path.resolve("node_modules", ".bin", "tsgo");
const tsBuildInfoFile = readFlagValue(finalArgs, "--tsBuildInfoFile");
if (tsBuildInfoFile) {
  fs.mkdirSync(path.dirname(path.resolve(tsBuildInfoFile)), { recursive: true });
}
const releaseLock = acquireLocalHeavyCheckLockSync({
  cwd: process.cwd(),
  env,
  toolName: "tsgo",
});

try {
  const result = await import("node:child_process").then(({ spawnSync }) =>
    spawnSync(tsgoPath, finalArgs, {
      stdio: "inherit",
      env,
      shell: process.platform === "win32",
    })
  );

  if (result.error) {
    throw result.error;
  }

  process.exitCode = result.status ?? 1;
} finally {
  releaseLock();
}

function readFlagValue(args, name) {
  for (let index = 0; index < args.length; index++) {
    const arg = args[index];
    if (arg === name) {
      return args[index + 1];
    }
    if (arg.startsWith(`${name}=`)) {
      return arg.slice(name.length + 1);
    }
  }
  return undefined;
}
)JS";

    std::vector<std::string> arguments;
    arguments.emplace_back("node");
    arguments.emplace_back("--input-type=module");
    arguments.emplace_back("-e");
    arguments.emplace_back(script);
    arguments.emplace_back("--");

    for (int i = 1; i < argc; ++i) {
        arguments.emplace_back(argv[i]);
    }

    std::vector<char*> command;
    command.reserve(arguments.size() + 1);
    for (auto& argument : arguments) {
        command.push_back(argument.data());
    }
    command.push_back(nullptr);

#ifdef _WIN32
    const intptr_t result = _spawnvp(_P_WAIT, "node", command.data());
    if (result == -1) {
        std::fprintf(stderr, "Failed to start node: %s\n", std::strerror(errno));
        return errno == ENOENT ? 127 : 126;
    }
    return static_cast<int>(result);
#else
    execvp("node", command.data());
    std::fprintf(stderr, "Failed to start node: %s\n", std::strerror(errno));
    return errno == ENOENT ? 127 : 126;
#endif
}
