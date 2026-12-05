#!/usr/bin/env lua
-- abstraction-provenance: {"artifact_sha256": "30aaec4f0e83c5d78f2bff65eb0e985116a0f28b7beab65b946cffbbe9e85b0c", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "lua"}
-- gateway-dashboard.html — portiert nach lua
-- Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
-- Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

local io = io
local string = string
local table = table

-- Funktion zum Generieren des HTML-Dokuments
local function generate_html()
  local html = {}
  
  table.insert(html, "<!DOCTYPE html>")
  table.insert(html, "<html lang=\"en\">")
  table.insert(html, "<head>")
  table.insert(html, "  <meta charset=\"UTF-8\">")
  table.insert(html, "  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">")
  table.insert(html, "  <title>OpenClaw — Gateway Dashboard</title>")
  table.insert(html, "  <link rel=\"stylesheet\" href=\"gateway-styles.css\">")
  table.insert(html, "</head>")
  table.insert(html, "<body>")
  table.insert(html, "  <header>")
  table.insert(html, "    <h1>OpenClaw Cluster</h1>")
  table.insert(html, "    <span id=\"cluster-status\" class=\"badge\">Checking...</span>")
  table.insert(html, "  </header>")
  table.insert(html, "")
  table.insert(html, "  <main>")
  table.insert(html, "    <section class=\"grid\">")
  table.insert(html, "      <div class=\"card\" id=\"gw1\">")
  table.insert(html, "        <h2>Gateway 1</h2>")
  table.insert(html, "        <p class=\"endpoint\">gateway1.openclaw.internal</p>")
  table.insert(html, "        <div class=\"status-dot\"></div>")
  table.insert(html, "      </div>")
  table.insert(html, "      <div class=\"card\" id=\"gw2\">")
  table.insert(html, "        <h2>Gateway 2</h2>")
  table.insert(html, "        <p class=\"endpoint\">gateway2.openclaw.internal</p>")
  table.insert(html, "        <div class=\"status-dot\"></div>")
  table.insert(html, "      </div>")
  table.insert(html, "    </section>")
  table.insert(html, "")
  table.insert(html, "    <section class=\"metrics\">")
  table.insert(html, "      <h2>Node Metrics</h2>")
  table.insert(html, "      <table>")
  table.insert(html, "        <thead>")
  table.insert(html, "          <tr><th>Node</th><th>Latency</th><th>Requests</th><th>Status</th></tr>")
  table.insert(html, "        </thead>")
  table.insert(html, "        <tbody id=\"metrics-body\">")
  table.insert(html, "          <tr><td colspan=\"4\">Loading...</td></tr>")
  table.insert(html, "        </tbody>")
  table.insert(html, "      </table>")
  table.insert(html, "    </section>")
  table.insert(html, "  </main>")
  table.insert(html, "")
  table.insert(html, "  <script>")
  table.insert(html, "    const GATEWAY_URL = window.OPENCLAW_URL || \"http://localhost:8080\";")
  table.insert(html, "")
  table.insert(html, "    async function pollStatus() {")
  table.insert(html, "      try {")
  table.insert(html, "        const res = await fetch(`${GATEWAY_URL}/health`);")
  table.insert(html, "        const ok = res.ok;")
  table.insert(html, "        document.getElementById(\"cluster-status\").textContent = ok ? \"Online\" : \"Degraded\";")
  table.insert(html, "        document.getElementById(\"cluster-status\").className = `badge ${ok ? \"ok\" : \"warn\"}`;")
  table.insert(html, "        document.querySelectorAll(\".status-dot\").forEach(d => d.className = `status-dot ${ok ? \"green\" : \"red\"}`);")
  table.insert(html, "      } catch {")
  table.insert(html, "        document.getElementById(\"cluster-status\").textContent = \"Offline\";")
  table.insert(html, "        document.getElementById(\"cluster-status\").className = \"badge error\";")
  table.insert(html, "      }")
  table.insert(html, "    }")
  table.insert(html, "")
  table.insert(html, "    pollStatus();")
  table.insert(html, "    setInterval(pollStatus, 5000);")
  table.insert(html, "  </script>")
  table.insert(html, "</body>")
  table.insert(html, "</html>")
  
  return table.concat(html, "\n") .. "\n"
end

-- Hauptprogramm: Schreibe das generierte HTML in eine Datei
local function main()
  local filename = arg[1] or "gateway-dashboard.html"
  
  local file, err = io.open(filename, "w")
  if not file then
    io.stderr:write("Fehler beim Schreiben der Datei '" .. filename .. "': " .. (err or "unbekannter Fehler") .. "\n")
    return 1
  end
  
  file:write(generate_html())
  file:close()
  
  io.stdout:write("HTML-Datei '" .. filename .. "' erfolgreich erzeugt.\n")
  return 0
end

-- Programm ausführen
os.exit(main())
