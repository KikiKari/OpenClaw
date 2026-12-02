#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "7e3eeda5b4893bbb5cb537f920193b687b109d9f176249e8f8883a6a47ddbedf", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "javascript"}
// client.py — portiert nach javascript
// Quelle: python, OpenClaw@main:openclaw/client.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

class GatewayClient {
    /** HTTP client for a single OpenClaw gateway node. */

    constructor(url, timeout = 5000) {
        this.url = url.replace(/\/+$/, ""); // Entferne abschließende Schrägstriche
        this.timeout = timeout;
    }

    async health() {
        const controller = new AbortController();
        const timeoutId = setTimeout(() => controller.abort(), this.timeout);

        try {
            const response = await fetch(`${this.url}/health`, {
                signal: controller.signal
            });
            clearTimeout(timeoutId);
            return await response.json();
        } catch (error) {
            clearTimeout(timeoutId);
            throw error;
        }
    }

    async send(payload, endpoint = "/api/agent") {
        const controller = new AbortController();
        const timeoutId = setTimeout(() => controller.abort(), this.timeout);

        try {
            const response = await fetch(`${this.url}${endpoint}`, {
                method: "POST",
                headers: {
                    "Content-Type": "application/json"
                },
                body: JSON.stringify(payload),
                signal: controller.signal
            });
            clearTimeout(timeoutId);
            return await response.json();
        } catch (error) {
            clearTimeout(timeoutId);
            throw error;
        }
    }
}

module.exports = { GatewayClient };
