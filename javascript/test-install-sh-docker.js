#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "dbde7e18e8a7f1d12aed3c92dcbcfca03a33a0d397ab5abd64fd7aa7452b7a42", "source_sha256": "278fa9d04bbe130d363a69eec32a3571662f14b090fddef8c225e1f634be6485", "target_language": "javascript"}
// test-install-sh-docker.sh — portiert nach javascript
// Quelle: shell, Manager: test-install-sh-docker.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

"use strict";

const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const http = require("node:http");
const net = require("node:net");
const { spawnSync } = require("node:child_process");

const ROOT_DIR = path.resolve(__dirname, "..");

const SMOKE_IMAGE = process.env.OPENCLAW_INSTALL_SMOKE_IMAGE || "openclaw-install-smoke:local";
const NONROOT_IMAGE = process.env.OPENCLAW_INSTALL_NONROOT_IMAGE || "openclaw-install-nonroot:local";
const SMOKE_PLATFORM = process.env.OPENCLAW_INSTALL_SMOKE_PLATFORM || "linux/amd64";
const NONROOT_PLATFORM = process.env.OPENCLAW_INSTALL_NONROOT_PLATFORM || SMOKE_PLATFORM;
const INSTALL_URL = process.env.OPENCLAW_INSTALL_URL || "https://openclaw.bot/install.sh";
const CLI_INSTALL_URL = process.env.OPENCLAW_INSTALL_CLI_URL || "https://openclaw.bot/install-cli.sh";
const PACKAGE_NAME = process.env.OPENCLAW_INSTALL_PACKAGE || "openclaw";
const SKIP_NONROOT = process.env.OPENCLAW_INSTALL_SMOKE_SKIP_NONROOT || "0";
const SKIP_SMOKE_IMAGE_BUILD = process.env.OPENCLAW_INSTALL_SMOKE_SKIP_IMAGE_BUILD || "0";
const SKIP_NONROOT_IMAGE_BUILD = process.env.OPENCLAW_INSTALL_NONROOT_SKIP_IMAGE_BUILD || "0";
const SKIP_UPDATE = process.env.OPENCLAW_INSTALL_SMOKE_SKIP_UPDATE || "0";
const UPDATE_BASELINE_VERSION = process.env.OPENCLAW_INSTALL_SMOKE_UPDATE_BASELINE || "2026.4.10";
const UPDATE_PACKAGE_SPEC = process.env.OPENCLAW_INSTALL_SMOKE_UPDATE_PACKAGE_SPEC || "";
const UPDATE_SKIP_LOCAL_BUILD = process.env.OPENCLAW_INSTALL_SMOKE_UPDATE_SKIP_LOCAL_BUILD || "0";
const UPDATE_HOST_ALIAS = process.env.OPENCLAW_INSTALL_SMOKE_UPDATE_HOST || "host.docker.internal";
let UPDATE_PORT = process.env.OPENCLAW_INSTALL_SMOKE_UPDATE_PORT || "";

const LATEST_DIR = fs.mkdtempSync(path.join(os.tmpdir(), "openclaw-latest-"));
const LATEST_FILE = path.join(LATEST_DIR, "latest");
const UPDATE_DIR = fs.mkdtempSync(path.join(os.tmpdir(), "openclaw-update-"));
const UPDATE_SERVER_LOG = path.join(UPDATE_DIR, "http.log");

let UPDATE_TGZ_FILE = "";
let BASELINE_TGZ_FILE = "";
let UPDATE_EXPECT_VERSION = "";
let BASELINE_TAG_URL = "";
let FRESH_TAG_URL = "";
let UPDATE_TAG_URL = "";
let updateServer;
let updateServerLogStream;

function echo(message) {
  process.stdout.write(`${message}\n`);
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    stdio: "inherit",
    ...options,
  });

  if (result.error) {
    process.stderr.write(`${result.error.message}\n`);
    process.exitCode = 1;
    throw new Error("command failed");
  }
  if (result.status !== 0) {
    process.exitCode = result.status === null ? 1 : result.status;
    throw new Error("command failed");
  }
}

function quietNpm(args, outputFile) {
  const fd = fs.openSync(outputFile, "w");
  try {
    run("npm", [...args, "--loglevel=error"], { stdio: ["inherit", fd, "inherit"] });
  } finally {
    fs.closeSync(fd);
  }
}

function packageFilename(jsonFile) {
  const raw = fs.readFileSync(jsonFile, "utf8") || "[]";
  const parsed = JSON.parse(raw);
  const last = Array.isArray(parsed) ? parsed.at(-1) : null;
  if (!last || typeof last.filename !== "string" || last.filename.length === 0) {
    throw new Error(`Invalid npm pack output in ${jsonFile}`);
  }
  return last.filename;
}

async function allocateHostPort() {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const address = server.address();
      if (!address || typeof address === "string") {
        server.close();
        reject(new Error("Unable to allocate a host port"));
        return;
      }
      const port = address.port;
      server.close((error) => error ? reject(error) : resolve(String(port)));
    });
  });
}

async function prepareUpdateTarball() {
  const packJsonFile = path.join(UPDATE_DIR, "pack.json");
  const baselinePackJsonFile = path.join(UPDATE_DIR, "baseline-pack.json");

  if (UPDATE_PACKAGE_SPEC) {
    echo(`==> Pack update tgz from spec: ${UPDATE_PACKAGE_SPEC}`);
    if (!UPDATE_EXPECT_VERSION) {
      process.stderr.write(
        "ERROR: OPENCLAW_INSTALL_SMOKE_UPDATE_EXPECT_VERSION is required with OPENCLAW_INSTALL_SMOKE_UPDATE_PACKAGE_SPEC\n",
      );
      process.exitCode = 1;
      throw new Error("missing expected update version");
    }
    quietNpm(
      ["pack", UPDATE_PACKAGE_SPEC, "--json", "--pack-destination", UPDATE_DIR],
      packJsonFile,
    );
  } else {
    echo("==> Build local release artifacts for update smoke");
    if (UPDATE_SKIP_LOCAL_BUILD !== "1") {
      run("pnpm", ["build"]);
      run("pnpm", ["ui:build"]);
    }
    UPDATE_EXPECT_VERSION = JSON.parse(fs.readFileSync("package.json", "utf8")).version;
    quietNpm(
      ["pack", "--ignore-scripts", "--json", "--pack-destination", UPDATE_DIR],
      packJsonFile,
    );
  }

  UPDATE_TGZ_FILE = packageFilename(packJsonFile);

  echo(`==> Pack baseline tgz: ${PACKAGE_NAME}@${UPDATE_BASELINE_VERSION}`);
  quietNpm(
    ["pack", `${PACKAGE_NAME}@${UPDATE_BASELINE_VERSION}`, "--json", "--pack-destination", UPDATE_DIR],
    baselinePackJsonFile,
  );
  BASELINE_TGZ_FILE = packageFilename(baselinePackJsonFile);
}

function sendUpdateFile(request, response) {
  let pathname;
  try {
    pathname = decodeURIComponent(new URL(request.url, "http://localhost").pathname);
  } catch {
    response.writeHead(400);
    response.end("Bad Request");
    return;
  }

  const filename = path.basename(pathname);
  const filePath = path.join(UPDATE_DIR, filename);

  if (request.method !== "GET" && request.method !== "HEAD") {
    response.writeHead(405, { Allow: "GET, HEAD" });
    response.end();
    return;
  }

  fs.stat(filePath, (statError, stat) => {
    if (statError || !stat.isFile()) {
      response.writeHead(404);
      response.end("Not Found");
      return;
    }

    response.writeHead(200, {
      "Content-Length": stat.size,
      "Content-Type": "application/octet-stream",
      "Last-Modified": stat.mtime.toUTCString(),
    });

    if (request.method === "HEAD") {
      response.end();
      return;
    }

    const stream = fs.createReadStream(filePath);
    stream.on("error", () => {
      if (!response.headersSent) response.writeHead(500);
      response.end();
    });
    stream.pipe(response);
  });
}

async function startUpdateServer() {
  if (!UPDATE_PORT) {
    UPDATE_PORT = await allocateHostPort();
  }

  BASELINE_TAG_URL = `http://${UPDATE_HOST_ALIAS}:${UPDATE_PORT}/${BASELINE_TGZ_FILE}`;
  FRESH_TAG_URL = `http://${UPDATE_HOST_ALIAS}:${UPDATE_PORT}/${UPDATE_TGZ_FILE}`;
  UPDATE_TAG_URL = `http://${UPDATE_HOST_ALIAS}:${UPDATE_PORT}/${UPDATE_TGZ_FILE}`;

  echo(`==> Serve baseline tgz: ${BASELINE_TAG_URL}`);
  echo(`==> Serve latest tgz: ${FRESH_TAG_URL}`);

  updateServerLogStream = fs.createWriteStream(UPDATE_SERVER_LOG, { flags: "a" });
  updateServer = http.createServer((request, response) => {
    updateServerLogStream.write(`${request.method} ${request.url}\n`);
    sendUpdateFile(request, response);
  });

  await new Promise((resolve, reject) => {
    updateServer.once("error", (error) => {
      updateServerLogStream.write(`${error.stack || error}\n`);
      reject(error);
    });
    updateServer.listen(Number(UPDATE_PORT), "0.0.0.0", resolve);
  });

  await new Promise((resolve) => setTimeout(resolve, 1000));
  if (!updateServer.listening) {
    process.stderr.write("ERROR: failed to start update tgz server\n");
    try {
      process.stderr.write(fs.readFileSync(UPDATE_SERVER_LOG, "utf8").split("\n").slice(-51).join("\n"));
    } catch {
      // Ignore log read failures.
    }
    process.exitCode = 1;
    throw new Error("update server failed to start");
  }
}

async function cleanup() {
  if (updateServer) {
    await new Promise((resolve) => updateServer.close(() => resolve()));
  }
  if (updateServerLogStream) {
    await new Promise((resolve) => updateServerLogStream.end(resolve));
  }
  fs.rmSync(LATEST_DIR, { recursive: true, force: true });
  fs.rmSync(UPDATE_DIR, { recursive: true, force: true });
}

async function main() {
  let latestVersion = "";
  const updateDockerHostArgs = os.platform() === "linux"
    ? ["--add-host", `${UPDATE_HOST_ALIAS}:host-gateway`]
    : [];

  if (SKIP_SMOKE_IMAGE_BUILD === "1") {
    echo(`==> Reuse prebuilt smoke image: ${SMOKE_IMAGE}`);
  } else {
    echo(`==> Build smoke image (upgrade, root): ${SMOKE_IMAGE}`);
    run("docker", [
      "build",
      "--platform", SMOKE_PLATFORM,
      "-t", SMOKE_IMAGE,
      "-f", path.join(ROOT_DIR, "scripts/docker/install-sh-smoke/Dockerfile"),
      path.join(ROOT_DIR, "scripts/docker"),
    ]);
  }

  if (SKIP_UPDATE === "1") {
    echo("==> Skip update smoke (OPENCLAW_INSTALL_SMOKE_SKIP_UPDATE=1)");
  } else {
    await prepareUpdateTarball();
    await startUpdateServer();

    echo(`==> Run installer smoke test (root): ${FRESH_TAG_URL}`);
    run("docker", [
      "run", "--rm", "-t",
      "--platform", SMOKE_PLATFORM,
      ...updateDockerHostArgs,
      "-v", `${LATEST_DIR}:/out`,
      "-e", `OPENCLAW_INSTALL_URL=${INSTALL_URL}`,
      "-e", `OPENCLAW_INSTALL_PACKAGE=${PACKAGE_NAME}`,
      "-e", "OPENCLAW_INSTALL_METHOD=npm",
      "-e", `OPENCLAW_INSTALL_FRESH_VERSION=${UPDATE_EXPECT_VERSION}`,
      "-e", `OPENCLAW_INSTALL_FRESH_TAG_URL=${FRESH_TAG_URL}`,
      "-e", "OPENCLAW_INSTALL_LATEST_OUT=/out/latest",
      "-e", "OPENCLAW_NO_ONBOARD=1",
      "-e", "OPENCLAW_NO_PROMPT=1",
      "-e", "DEBIAN_FRONTEND=noninteractive",
      SMOKE_IMAGE,
    ]);

    if (fs.existsSync(LATEST_FILE)) {
      latestVersion = fs.readFileSync(LATEST_FILE, "utf8").replace(/\n+$/, "");
    }

    echo(`==> Run update smoke (${UPDATE_BASELINE_VERSION} -> ${UPDATE_EXPECT_VERSION})`);
    run("docker", [
      "run", "--rm", "-t",
      "--platform", SMOKE_PLATFORM,
      ...updateDockerHostArgs,
      "-e", `OPENCLAW_INSTALL_PACKAGE=${PACKAGE_NAME}`,
      "-e", "OPENCLAW_INSTALL_SMOKE_MODE=update",
      "-e", `OPENCLAW_INSTALL_UPDATE_BASELINE=${UPDATE_BASELINE_VERSION}`,
      "-e", `OPENCLAW_INSTALL_UPDATE_BASELINE_TAG_URL=${BASELINE_TAG_URL}`,
      "-e", `OPENCLAW_INSTALL_UPDATE_EXPECT_VERSION=${UPDATE_EXPECT_VERSION}`,
      "-e", `OPENCLAW_INSTALL_UPDATE_TAG_URL=${UPDATE_TAG_URL}`,
      "-e", "OPENCLAW_NO_ONBOARD=1",
      "-e", "OPENCLAW_NO_PROMPT=1",
      "-e", "DEBIAN_FRONTEND=noninteractive",
      SMOKE_IMAGE,
    ]);
  }

  if (SKIP_NONROOT === "1") {
    echo("==> Skip non-root installer smoke (OPENCLAW_INSTALL_SMOKE_SKIP_NONROOT=1)");
  } else {
    if (SKIP_NONROOT_IMAGE_BUILD === "1") {
      echo(`==> Reuse prebuilt non-root image: ${NONROOT_IMAGE}`);
    } else {
      echo(`==> Build non-root image: ${NONROOT_IMAGE}`);
      run("docker", [
        "build",
        "--platform", NONROOT_PLATFORM,
        "-t", NONROOT_IMAGE,
        "-f", path.join(ROOT_DIR, "scripts/docker/install-sh-nonroot/Dockerfile"),
        path.join(ROOT_DIR, "scripts/docker"),
      ]);
    }

    echo(`==> Run installer non-root test: ${INSTALL_URL}`);
    run("docker", [
      "run", "--rm", "-t",
      "--platform", NONROOT_PLATFORM,
      "-e", `OPENCLAW_INSTALL_URL=${INSTALL_URL}`,
      "-e", `OPENCLAW_INSTALL_PACKAGE=${PACKAGE_NAME}`,
      "-e", "OPENCLAW_INSTALL_METHOD=npm",
      "-e", `OPENCLAW_INSTALL_EXPECT_VERSION=${latestVersion}`,
      "-e", "OPENCLAW_NO_ONBOARD=1",
      "-e", "OPENCLAW_NO_PROMPT=1",
      "-e", "DEBIAN_FRONTEND=noninteractive",
      NONROOT_IMAGE,
    ]);
  }

  if ((process.env.OPENCLAW_INSTALL_SMOKE_SKIP_CLI || "0") === "1") {
    echo("==> Skip CLI installer smoke (OPENCLAW_INSTALL_SMOKE_SKIP_CLI=1)");
    return;
  }

  if (SKIP_NONROOT === "1") {
    echo("==> Skip CLI installer smoke (non-root image skipped)");
    return;
  }

  echo("==> Run CLI installer non-root test (same image)");
  run("docker", [
    "run", "--rm", "-t",
    "--platform", NONROOT_PLATFORM,
    "--entrypoint", "/bin/bash",
    "-e", `OPENCLAW_INSTALL_URL=${INSTALL_URL}`,
    "-e", `OPENCLAW_INSTALL_CLI_URL=${CLI_INSTALL_URL}`,
    "-e", "OPENCLAW_NO_ONBOARD=1",
    "-e", "OPENCLAW_NO_PROMPT=1",
    "-e", "DEBIAN_FRONTEND=noninteractive",
    NONROOT_IMAGE,
    "-lc",
    `curl -fsSL "${CLI_INSTALL_URL}" | bash -s -- --set-npm-prefix --no-onboard`,
  ]);
}

main()
  .catch((error) => {
    if (!process.exitCode) {
      process.stderr.write(`${error.message}\n`);
      process.exitCode = 1;
    }
  })
  .finally(cleanup)
  .catch((error) => {
    process.stderr.write(`${error.message}\n`);
    process.exitCode = process.exitCode || 1;
  });
