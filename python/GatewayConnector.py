#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "6a987432729d676ae52ef42f0ec1b036906092229fac0b1c49862422ae7c794c", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "python"}
# GatewayConnector.java — portiert nach python
# Quelle: java, OpenClaw@main:examples/GatewayConnector.java
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import sys
import urllib.request
import urllib.error
import socket

class GatewayConnector:
    def __init__(self, base_url):
        self.base_url = base_url

    def check_health(self):
        url = f"{self.base_url}/health"
        try:
            request = urllib.request.Request(url)
            response = urllib.request.urlopen(request, timeout=5)
            return response.getcode()
        except urllib.error.HTTPError as e:
            return e.code
        except (urllib.error.URLError, socket.timeout):
            # Map common Java timeout/connect exceptions to Python equivalents
            raise Exception("Connection failed or timed out")

if __name__ == "__main__":
    url = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8080"
    try:
        status = GatewayConnector(url).check_health()
        print(f"Gateway {url} -> HTTP {status}")
    except Exception as e:
        print(f"Error checking gateway health: {e}")
        sys.exit(1)
