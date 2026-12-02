#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "38e85e7620923e13d46d0425a9f6cf2475d42846e147b5435a71ca7f862d02e2", "source_sha256": "d273395243fc246e0a80abc9279dec1092f823c3ce3d8e63970024565a7391a2", "target_language": "javascript"}
// cluster.py — portiert nach javascript
// Quelle: python, OpenClaw@main:openclaw/cluster.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

const { GatewayClient } = require('./client');

class ClusterManager {
  /** Manages a pool of OpenClaw gateway nodes. */

  constructor(nodes) {
    this.nodes = nodes.map(n => new GatewayClient(n));
  }

  async healthCheck() {
    const check = async (client) => {
      try {
        await client.health();
        return { url: client.url, status: "ok" };
      } catch (exc) {
        return { url: client.url, status: "error", error: String(exc) };
      }
    };

    // Use Promise.all to execute all checks concurrently
    const results = await Promise.all(
      this.nodes.map(node => check(node))
    );
    return results;
  }

  async broadcast(payload) {
    // Execute all sends concurrently and wait for all to complete
    const results = await Promise.all(
      this.nodes.map(n => n.send(payload))
    );
    return results;
  }
}

module.exports = { ClusterManager };
