// abstraction-provenance: {"artifact_sha256": "15e7c3974db052f10a7adae85f96f02ed404ba9d6e3aac1bb4db4a57822b22af", "source_sha256": "a1805aea1655d2760f0aa6fe9d137718ec6b67c1eb8b7d25c2b93d461eea3215", "target_language": "cpp"}
// build-docs-list.mjs — portiert nach cpp
// Quelle: javascript, Manager: build-docs-list.mjs
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>
#include <sys/stat.h>
#include <unistd.h>

namespace fs = std::filesystem;

static constexpr char kRoot[] = "..";
static constexpr char kBinDir[] = "bin";
static constexpr char kBinPath[] = "bin/docs-list";

static std::string resolveRoot()
{
    return fs::path(fs::path(__FILE__).parent_path().parent_path()).string();
}

static std::string resolveBinPath()
{
    return fs::path(resolveRoot() / kBinDir / kBinPath).string();
}

static void ensureBinDir()
{
    fs::create_directories(resolveRoot() / kBinDir);
}

static std::string makeWrapper()
{
    return R"(#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const script = path.join(here, "..", "scripts", "docs-list.js");

const result = spawnSync(process.execPath, [script], { stdio: "inherit" });
process.exit(result.status ?? 1);
)";
}

static void writeBinPath()
{
    ensureBinDir();
    std::ofstream out(resolveBinPath(), std::ios::binary);
    out << makeWrapper();
    out.close();
    chmod(resolveBinPath().c_str(), 0755);
}

int main()
{
    writeBinPath();
    return 0;
}
