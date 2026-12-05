// abstraction-provenance: {"artifact_sha256": "e13a64b694496cc71393f0fce790e1b2fd9294d2e7bf3a5de8cae63c77b47afa", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "c"}
// gateway-dashboard.html — portiert nach c
// Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_LINE_LEN 256

// Hilfsfunktion zum Schreiben einer Zeile in die Datei
static void write_line(FILE *fp, const char *line) {
    fprintf(fp, "%s\n", line);
}

// Erzeugt das HTML-Dokument und schreibt es in die angegebene Datei
int generate_gateway_dashboard(const char *filename) {
    FILE *fp = fopen(filename, "w");
    if (!fp) {
        perror("Fehler beim Öffnen der Ausgabedatei");
        return -1;
    }

    // HTML-Struktur erzeugen
    write_line(fp, "<!DOCTYPE html>");
    write_line(fp, "<html lang=\"en\">");
    write_line(fp, "<head>");
    write_line(fp, "  <meta charset=\"UTF-8\">");
    write_line(fp, "  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">");
    write_line(fp, "  <title>OpenClaw — Gateway Dashboard</title>");
    write_line(fp, "  <link rel=\"stylesheet\" href=\"gateway-styles.css\">");
    write_line(fp, "</head>");
    write_line(fp, "<body>");
    write_line(fp, "  <header>");
    write_line(fp, "    <h1>OpenClaw Cluster</h1>");
    write_line(fp, "    <span id=\"cluster-status\" class=\"badge\">Checking...</span>");
    write_line(fp, "  </header>");
    write_line(fp, "");
    write_line(fp, "  <main>");
    write_line(fp, "    <section class=\"grid\">");
    write_line(fp, "      <div class=\"card\" id=\"gw1\">");
    write_line(fp, "        <h2>Gateway 1</h2>");
    write_line(fp, "        <p class=\"endpoint\">gateway1.openclaw.internal</p>");
    write_line(fp, "        <div class=\"status-dot\"></div>");
    write_line(fp, "      </div>");
    write_line(fp, "      <div class=\"card\" id=\"gw2\">");
    write_line(fp, "        <h2>Gateway 2</h2>");
    write_line(fp, "        <p class=\"endpoint\">gateway2.openclaw.internal</p>");
    write_line(fp, "        <div class=\"status-dot\"></div>");
    write_line(fp, "      </div>");
    write_line(fp, "    </section>");
    write_line(fp, "");
    write_line(fp, "    <section class=\"metrics\">");
    write_line(fp, "      <h2>Node Metrics</h2>");
    write_line(fp, "      <table>");
    write_line(fp, "        <thead>");
    write_line(fp, "          <tr><th>Node</th><th>Latency</th><th>Requests</th><th>Status</th></tr>");
    write_line(fp, "        </thead>");
    write_line(fp, "        <tbody id=\"metrics-body\">");
    write_line(fp, "          <tr><td colspan=\"4\">Loading...</td></tr>");
    write_line(fp, "        </tbody>");
    write_line(fp, "      </table>");
    write_line(fp, "    </section>");
    write_line(fp, "  </main>");
    write_line(fp, "");
    write_line(fp, "  <script>");
    write_line(fp, "    const GATEWAY_URL = window.OPENCLAW_URL || \"http://localhost:8080\";");
    write_line(fp, "");
    write_line(fp, "    async function pollStatus() {");
    write_line(fp, "      try {");
    write_line(fp, "        const res = await fetch(`${GATEWAY_URL}/health`);");
    write_line(fp, "        const ok = res.ok;");
    write_line(fp, "        document.getElementById(\"cluster-status\").textContent = ok ? \"Online\" : \"Degraded\";");
    write_line(fp, "        document.getElementById(\"cluster-status\").className = `badge ${ok ? \"ok\" : \"warn\"}`;");
    write_line(fp, "        document.querySelectorAll(\".status-dot\").forEach(d => d.className = `status-dot ${ok ? \"green\" : \"red\"}`);");
    write_line(fp, "      } catch {");
    write_line(fp, "        document.getElementById(\"cluster-status\").textContent = \"Offline\";");
    write_line(fp, "        document.getElementById(\"cluster-status\").className = \"badge error\";");
    write_line(fp, "      }");
    write_line(fp, "    }");
    write_line(fp, "");
    write_line(fp, "    pollStatus();");
    write_line(fp, "    setInterval(pollStatus, 5000);");
    write_line(fp, "  </script>");
    write_line(fp, "</body>");
    write_line(fp, "</html>");

    fclose(fp);
    return 0;
}

// Hauptfunktion: Erwartet den Dateinamen als Kommandozeilenparameter
int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Verwendung: %s <ausgabedatei>\n", argv[0]);
        return 1;
    }

    return generate_gateway_dashboard(argv[1]);
}
