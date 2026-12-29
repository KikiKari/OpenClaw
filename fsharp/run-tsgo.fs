// abstraction-provenance: {"artifact_sha256": "126d05464100b9b1e5e43b922b51319e172c7687c5e46333d47197355703084d", "source_sha256": "5425378c778f4ef6ac0e8404ecffe774c2d3aea6bad539b4fd772554e566f469", "target_language": "fsharp"}
// run-tsgo.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-tsgo.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

let bridge =
    """import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

const runtime = await import(pathToFileURL(process.argv[1]).href);
const { args: finalArgs, env } = runtime.applyLocalTsgoPolicy(process.argv.slice(2), process.env);

const tsgoPath = path.resolve("node_modules", ".bin", "tsgo");
const tsBuildInfoFile = readFlagValue(finalArgs, "--tsBuildInfoFile");
if (tsBuildInfoFile) {
  fs.mkdirSync(path.dirname(path.resolve(tsBuildInfoFile)), { recursive: true });
}
const releaseLock = runtime.acquireLocalHeavyCheckLockSync({
  cwd: process.cwd(),
  env,
  toolName: "tsgo",
});

try {
  const result = spawnSync(tsgoPath, finalArgs, {
    stdio: "inherit",
    env,
    shell: process.platform === "win32",
  });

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
}"""

let runtimePath =
    Path.Combine(__SOURCE_DIRECTORY__, "lib", "local-heavy-check-runtime.mjs")

let startInfo = ProcessStartInfo()
startInfo.FileName <- "node"
startInfo.UseShellExecute <- false
startInfo.ArgumentList.Add("-e")
startInfo.ArgumentList.Add(bridge)
startInfo.ArgumentList.Add("--")
startInfo.ArgumentList.Add(runtimePath)

for argument in Environment.GetCommandLineArgs() |> Array.skip 1 do
    startInfo.ArgumentList.Add(argument)

use process = Process.Start(startInfo)
process.WaitForExit()
Environment.Exit(process.ExitCode)
