#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "092122ce689b1413e4a16f88ad60d1434ccb9d47cc9bf996ea0096c1e58385d8", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "perl6"}
# gateway-dashboard.html — portiert nach perl6
# Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use v6;

sub head-section(--> Str) {
    my @l;
    @l.push: '  <head>';
    @l.push: '    <meta charset="UTF-8">';
    @l.push: '    <meta name="viewport" content="width=device-width, initial-scale=1.0">';
    @l.push: '    <title>OpenClaw — Gateway Dashboard</title>';
    @l.push: '    <link rel="stylesheet" href="gateway-styles.css">';
    @l.push: '  </head>';
    @l.join("\n");
}

sub gateway-card(Str $id, Str $title, Str $endpoint --> Str) {
    my @l;
    @l.push: qq[      <div class="card" id="{$id}">];
    @l.push: qq[        <h2>{$title}</h2>];
    @l.push: qq[        <p class="endpoint">{$endpoint}</p>];
    @l.push: qq[        <div class="status-dot"></div>];
    @l.push: qq[      </div>];
    @l.join("\n");
}

sub grid-section(--> Str) {
    my @l;
    @l.push: '    <section class="grid">';
    @l.push: gateway-card('gw1', 'Gateway 1', 'gateway1.openclaw.internal');
    @l.push: gateway-card('gw2', 'Gateway 2', 'gateway2.openclaw.internal');
    @l.push: '    </section>';
    @l.join("\n");
}

sub metrics-section(--> Str) {
    my @l;
    @l.push: '    <section class="metrics">';
    @l.push: '      <h2>Node Metrics</h2>';
    @l.push: '      <table>';
    @l.push: '        <thead>';
    @l.push: '          <tr><th>Node</th><th>Latency</th><th>Requests</th><th>Status</th></tr>';
    @l.push: '        </thead>';
    @l.push: '        <tbody id="metrics-body">';
    @l.push: '          <tr><td colspan="4">Loading...</td></tr>';
    @l.push: '        </tbody>';
    @l.push: '      </table>';
    @l.push: '    </section>';
    @l.join("\n");
}

sub header-section(--> Str) {
    my @l;
    @l.push: '  <header>';
    @l.push: '    <h1>OpenClaw Cluster</h1>';
    @l.push: '    <span id="cluster-status" class="badge">Checking...</span>';
    @l.push: '  </header>';
    @l.join("\n");
}

sub main-section(--> Str) {
    my @l;
    @l.push: '  <main>';
    @l.push: grid-section();
    @l.push: '';
    @l.push: metrics-section();
    @l.push: '  </main>';
    @l.join("\n");
}

sub script-section(--> Str) {
    my $js = q:to/JS/;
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
    my @l;
    @l.push: '  <script>';
    @l.push: $js.lines.map({ '    ' ~ $_ }).join("\n");
    @l.push: '  </script>';
    @l.join("\n");
}

sub build-document(--> Str) {
    my @l;
    @l.push: '<!DOCTYPE html>';
    @l.push: '<html lang="en">';
    @l.push: head-section();
    @l.push: '<body>';
    @l.push: header-section();
    @l.push: '';
    @l.push: main-section();
    @l.push: '';
    @l.push: script-section();
    @l.push: '</body>';
    @l.push: '</html>';
    @l.join("\n") ~ "\n";
}

sub MAIN(Str $file = 'gateway-dashboard.html') {
    $file.IO.spurt(build-document());
}
