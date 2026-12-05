// abstraction-provenance: {"artifact_sha256": "e508fe39b88899b1d1ff79d6c4a22c57a5b17f7620396234d1035b536f46b9c7", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "java"}
// gateway-dashboard.html — portiert nach java
// Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

public class GatewayDashboardGenerator {
    public static void main(String[] args) throws IOException {
        if (args.length < 1) {
            System.err.println("Usage: java GatewayDashboardGenerator <output-file>");
            System.exit(1);
        }

        String html = generateDashboard();
        Files.writeString(Path.of(args[0]), html, StandardCharsets.UTF_8);
    }

    private static String generateDashboard() {
        StringBuilder sb = new StringBuilder();

        sb.append("<!DOCTYPE html>\n");
        sb.append("<html lang=\"en\">\n");
        sb.append("<head>\n");
        sb.append("  <meta charset=\"UTF-8\">\n");
        sb.append("  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n");
        sb.append("  <title>OpenClaw \u2014 Gateway Dashboard</title>\n");
        sb.append("  <link rel=\"stylesheet\" href=\"gateway-styles.css\">\n");
        sb.append("</head>\n");
        sb.append("<body>\n");
        sb.append("  <header>\n");
        sb.append("    <h1>OpenClaw Cluster</h1>\n");
        sb.append("    <span id=\"cluster-status\" class=\"badge\">Checking...</span>\n");
        sb.append("  </header>\n");
        sb.append("\n");
        sb.append("  <main>\n");
        sb.append("    <section class=\"grid\">\n");
        sb.append("      <div class=\"card\" id=\"gw1\">\n");
        sb.append("        <h2>Gateway 1</h2>\n");
        sb.append("        <p class=\"endpoint\">gateway1.openclaw.internal</p>\n");
        sb.append("        <div class=\"status-dot\"></div>\n");
        sb.append("      </div>\n");
        sb.append("      <div class=\"card\" id=\"gw2\">\n");
        sb.append("        <h2>Gateway 2</h2>\n");
        sb.append("        <p class=\"endpoint\">gateway2.openclaw.internal</p>\n");
        sb.append("        <div class=\"status-dot\"></div>\n");
        sb.append("      </div>\n");
        sb.append("    </section>\n");
        sb.append("\n");
        sb.append("    <section class=\"metrics\">\n");
        sb.append("      <h2>Node Metrics</h2>\n");
        sb.append("      <table>\n");
        sb.append("        <thead>\n");
        sb.append("          <tr><th>Node</th><th>Latency</th><th>Requests</th><th>Status</th></tr>\n");
        sb.append("        </thead>\n");
        sb.append("        <tbody id=\"metrics-body\">\n");
        sb.append("          <tr><td colspan=\"4\">Loading...</td></tr>\n");
        sb.append("        </tbody>\n");
        sb.append("      </table>\n");
        sb.append("    </section>\n");
        sb.append("  </main>\n");
        sb.append("\n");
        sb.append("  <script>\n");
        sb.append("    const GATEWAY_URL = window.OPENCLAW_URL || \"http://localhost:8080\";\n");
        sb.append("\n");
        sb.append("    async function pollStatus() {\n");
        sb.append("      try {\n");
        sb.append("        const res = await fetch(`${GATEWAY_URL}/health`);\n");
        sb.append("        const ok = res.ok;\n");
        sb.append("        document.getElementById(\"cluster-status\").textContent = ok ? \"Online\" : \"Degraded\";\n");
        sb.append("        document.getElementById(\"cluster-status\").className = `badge ${ok ? \"ok\" : \"warn\"}`;\n");
        sb.append("        document.querySelectorAll(\".status-dot\").forEach(d => d.className = `status-dot ${ok ? \"green\" : \"red\"}`);\n");
        sb.append("      } catch {\n");
        sb.append("        document.getElementById(\"cluster-status\").textContent = \"Offline\";\n");
        sb.append("        document.getElementById(\"cluster-status\").className = \"badge error\";\n");
        sb.append("      }\n");
        sb.append("    }\n");
        sb.append("\n");
        sb.append("    pollStatus();\n");
        sb.append("    setInterval(pollStatus, 5000);\n");
        sb.append("  </script>\n");
        sb.append("</body>\n");
        sb.append("</html>\n");

        return sb.toString();
    }
}
