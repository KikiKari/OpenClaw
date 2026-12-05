#!/usr/bin/env bash
# abstraction-provenance: {"artifact_sha256": "5bda58e66a8a986335e018361b8bc1dc2683a088d55f9742217e18463a310792", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "shell"}
# gateway-dashboard.html — portiert nach shell
# Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

set -euo pipefail

if [[ $# -ne 1 ]]; then
  printf 'Usage: %s <output-file>\n' "${0##*/}" >&2
  exit 1
fi

out=$1

emit_doctype() {
  printf '%s\n' '<!DOCTYPE html>'
}

emit_head() {
  cat <<'EOF'
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>OpenClaw — Gateway Dashboard</title>
  <link rel="stylesheet" href="gateway-styles.css">
</head>
EOF
}

emit_header() {
  cat <<'EOF'
<body>
  <header>
    <h1>OpenClaw Cluster</h1>
    <span id="cluster-status" class="badge">Checking...</span>
  </header>
EOF
}

emit_grid_open() {
  cat <<'EOF'

  <main>
    <section class="grid">
EOF
}

emit_gateway_card() {
  local id=$1 name=$2 endpoint=$3
  cat <<EOF
      <div class="card" id="${id}">
        <h2>${name}</h2>
        <p class="endpoint">${endpoint}</p>
        <div class="status-dot"></div>
      </div>
EOF
}

emit_grid_close() {
  cat <<'EOF'
    </section>
EOF
}

emit_metrics() {
  cat <<'EOF'

    <section class="metrics">
      <h2>Node Metrics</h2>
      <table>
        <thead>
          <tr><th>Node</th><th>Latency</th><th>Requests</th><th>Status</th></tr>
        </thead>
        <tbody id="metrics-body">
          <tr><td colspan="4">Loading...</td></tr>
        </tbody>
      </table>
    </section>
  </main>
EOF
}

emit_script() {
  cat <<'EOF'

  <script>
    const GATEWAY_URL = window.OPENCLAW_URL || "http://localhost:8080";

    async function pollStatus() {
      try {
        const res = await fetch(`${GATEWAY_URL}/health`);
        const ok = res.ok;
        document.getElementById("cluster-status").textContent = ok ? "Online" : "Degraded";
        document.getElementById("cluster-status").className = `badge ${ok ? "ok" : "warn"}`;
        document.querySelectorAll(".status-dot").forEach(d => d.className = `status-dot ${ok ? "green" : "red"}`);
      } catch {
        document.getElementById("cluster-status").textContent = "Offline";
        document.getElementById("cluster-status").className = "badge error";
      }
    }

    pollStatus();
    setInterval(pollStatus, 5000);
  </script>
</body>
</html>
EOF
}

gateways=(
  "gw1|Gateway 1|gateway1.openclaw.internal"
  "gw2|Gateway 2|gateway2.openclaw.internal"
)

{
  emit_doctype
  emit_head
  emit_header
  emit_grid_open
  for gw in "${gateways[@]}"; do
    IFS='|' read -r id name endpoint <<< "$gw"
    emit_gateway_card "$id" "$name" "$endpoint"
  done
  emit_grid_close
  emit_metrics
  emit_script
} > "$out"
