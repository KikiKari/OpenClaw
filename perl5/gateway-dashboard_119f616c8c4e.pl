#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "12d9adbc0bf4a0473d94ef02b1a2566ca39998cc6d2130c92e23045e46c1991b", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "perl5"}
# gateway-dashboard.html — portiert nach perl5
# Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;

my $output_file = shift @ARGV;
if (!defined $output_file) {
    die "Usage: $0 <output-file>\n";
}

open(my $fh, '>', $output_file) or die "Cannot open $output_file: $!";
binmode($fh, ':encoding(UTF-8)');

# Data for gateways
my @gateways = (
    { id => 'gw1', name => 'Gateway 1', endpoint => 'gateway1.openclaw.internal' },
    { id => 'gw2', name => 'Gateway 2', endpoint => 'gateway2.openclaw.internal' },
);

# Data for metrics table headers
my @metrics_headers = ('Node', 'Latency', 'Requests', 'Status');

# JavaScript code
my $script = <<'JS';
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
JS

print $fh <<'HTML';
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>OpenClaw — Gateway Dashboard</title>
  <link rel="stylesheet" href="gateway-styles.css">
</head>
<body>
  <header>
    <h1>OpenClaw Cluster</h1>
    <span id="cluster-status" class="badge">Checking...</span>
  </header>

  <main>
    <section class="grid">
HTML

for my $gw (@gateways) {
    print $fh <<"HTML";
      <div class="card" id="$gw->{id}">
        <h2>$gw->{name}</h2>
        <p class="endpoint">$gw->{endpoint}</p>
        <div class="status-dot"></div>
      </div>
HTML
}

print $fh <<'HTML';
    </section>

    <section class="metrics">
      <h2>Node Metrics</h2>
      <table>
        <thead>
HTML

my $header_row = join('', map { "<th>$_</th>" } @metrics_headers);
print $fh "          <tr>$header_row</tr>\n";

print $fh <<'HTML';
        </thead>
        <tbody id="metrics-body">
          <tr><td colspan="4">Loading...</td></tr>
        </tbody>
      </table>
    </section>
  </main>

  <script>
HTML

print $fh $script;

print $fh <<'HTML';
  </script>
</body>
</html>
HTML

close($fh);
