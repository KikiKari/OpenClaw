#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "89d1ba236a294f2791d22b79364bb3d9930be0b38e525738b4859a64065d6f0c", "source_sha256": "48094cd28e1034db710424eac1c575df811d49d639df09a606740c676f1e8332", "target_language": "javascript"}
// extract-tiktok-streamlink.sh — portiert nach javascript
// Quelle: shell, Manager: extract-tiktok-streamlink.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { spawn } = require('node:child_process');
const { execFileSync } = require('node:child_process');
const path = require('node:path');
const os = require('node:os');

const USAGE_MESSAGE =
  '{"success":false,"method":"streamlink","error":"Usage: extract-tiktok-streamlink.sh <username> [quality] [--json]"}';

function nowIsoTimestamp() {
  const now = new Date();
  const year = String(now.getFullYear());
  const month = String(now.getMonth() + 1).padStart(2, '0');
  const day = String(now.getDate()).padStart(2, '0');
  const hours = String(now.getHours()).padStart(2, '0');
  const minutes = String(now.getMinutes()).padStart(2, '0');
  const seconds = String(now.getSeconds()).padStart(2, '0');
  return `${year}-${month}-${day}T${hours}:${minutes}:${seconds}Z`;
}

function isJsonFlag(value) {
  return value === '--json';
}

function isStreamlinkInstalled() {
  try {
    const result = spawnSync('streamlink', ['--version'], {
      stdio: ['ignore', 'pipe', 'ignore'],
      timeout: 10000,
    });
    return result.status === 0;
  } catch {
    return false;
  }
}

function extractUrlFromJsonOutput(output) {
  try {
    const data = JSON.parse(output);
    const url = data.url;
    if (url) {
      return url;
    }
    if (data.streams) {
      for (const key of ['best', 'worst']) {
        if (data.streams[key] && data.streams[key].url) {
          return data.streams[key].url;
        }
      }
      for (const key of Object.keys(data.streams)) {
        if (data.streams[key].url) {
          return data.streams[key].url;
        }
      }
    }
  } catch {
    // Fallthrough: output is not valid JSON.
  }
  return '';
}

function extractUrlFromRawOutput(output) {
  const match = output.match(/"url":\s*"\K[^"]+(?:\.flv|\.m3u8)[^"]*/);
  return match ? match[0] : '';
}

function extractMetadataFromJsonOutput(output) {
  try {
    const data = JSON.parse(output);
    const metadata = data.metadata || {};
    return {
      author: metadata.author || '',
      title: metadata.title || '',
    };
  } catch {
    return { author: '', title: '' };
  }
}

function runStreamlink(args, options = {}) {
  return new Promise((resolve, reject) => {
    const timeout = options.timeout || 30000;
    const child = spawn('streamlink', args, {
      stdio: ['ignore', 'pipe', 'ignore'],
      timeout,
    });

    let stdout = '';
    let timedOut = false;

    child.stdout.on('data', (chunk) => {
      stdout += chunk.toString('utf8');
    });

    child.on('error', (error) => {
      reject(error);
    });

    child.on('close', (code) => {
      if (timedOut) {
        resolve({ exitCode: -1, output: stdout });
        return;
      }
      resolve({ exitCode: code ?? 1, output: stdout });
    });

    setTimeout(() => {
      timedOut = true;
      child.kill('SIGKILL');
    }, timeout);
  });
}

function main() {
  const args = process.argv.slice(2);

  const username = args[0] || '';
  const quality = args[1] || 'best';
  const jsonFlag = args[2] || '';

  if (!username) {
    process.stderr.write(`${USAGE_MESSAGE}\n`);
    process.exit(1);
  }

  const liveUrl = `https://www.tiktok.com/@${username}/live`;
  const timestamp = nowIsoTimestamp();

  if (!isStreamlinkInstalled()) {
    process.stdout.write(
      JSON.stringify({
        success: false,
        method: 'streamlink',
        error: 'streamlink not installed',
        timestamp,
      })
    );
    process.exit(1);
  }

  const jsonMode = isJsonFlag(jsonFlag);

  const jsonResult = runStreamlink([
    '--json',
    liveUrl,
    quality,
  ]);

  jsonResult.then((result) => {
    const output = result.output || '';
    const exitCode = result.exitCode;

    if (exitCode !== 0 || !output) {
      const urlResult = runStreamlink([
        '--stream-url',
        liveUrl,
        quality,
      ]);

      let url = '';
      if (urlResult.exitCode !== 0 || !urlResult.output) {
        if (quality !== 'best') {
          urlResult = runStreamlink([
            '--stream-url',
            liveUrl,
            'best',
          ]);
        }
      }
      url = urlResult.output || '';

      if (url) {
        if (jsonMode) {
          process.stdout.write(
            JSON.stringify({
              success: true,
              method: 'streamlink',
              username,
              url,
              quality,
              timestamp,
            })
          );
        } else {
          process.stdout.write(`${url}\n`);
        }
        process.exit(0);
      }

      if (jsonMode) {
        process.stdout.write(
          JSON.stringify({
            success: false,
            method: 'streamlink',
            username,
            error: 'streamlink failed or no stream found',
            timestamp,
          })
        );
      } else {
        process.stderr.write(`ERROR: streamlink failed for @${username}\n`);
      }
      process.exit(1);
      return;
    }

    let url = extractUrlFromJsonOutput(output);

    if (!url) {
      url = extractUrlFromRawOutput(output);
    }

    if (url) {
      let metadata = { author: '', title: '' };
      if (jsonMode) {
        metadata = extractMetadataFromJsonOutput(output);
      }

      if (jsonMode) {
        process.stdout.write(
          JSON.stringify({
            success: true,
            method: 'streamlink',
            username,
            url,
            quality,
            author: metadata.author,
            title: metadata.title,
            timestamp,
          })
        );
      } else {
        process.stdout.write(`${url}\n`);
      }
      process.exit(0);
    }

    if (jsonMode) {
      process.stdout.write(
        JSON.stringify({
          success: false,
          method: 'streamlink',
          username,
          error: 'Could not extract URL from streamlink output',
          timestamp,
        })
      );
    } else {
      process.stderr.write(`ERROR: Could not extract URL for @${username}\n`);
    }
    process.exit(1);
  });
}

main();
