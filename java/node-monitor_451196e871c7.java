// abstraction-provenance: {"artifact_sha256": "1b790d2c196efbeff2d1d1299756391bed8ac70ee309d1727478b1711b2c80fc", "source_sha256": "ed59efd19fa280b88488d50ce98f4213a84c5f833eacd98c7cb448f570c805fe", "target_language": "java"}
// node-monitor.html — portiert nach java
// Quelle: html, OpenClaw@main:examples/node-monitor.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

import java.io.BufferedWriter;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;

public class NodeMonitorGenerator {

    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("Usage: java NodeMonitorGenerator <output-file-path>");
            System.exit(1);
        }

        String outputPath = args[0];
        try {
            String htmlContent = generateHtml();
            writeToFile(outputPath, htmlContent);
            System.out.println("HTML file successfully generated at: " + outputPath);
        } catch (IOException e) {
            System.err.println("Error writing file: " + e.getMessage());
            System.exit(2);
        }
    }

    private static String generateHtml() {
        StringBuilder sb = new StringBuilder();

        sb.append("<!DOCTYPE html>\n");
        sb.append("<html lang=\"en\">\n");
        sb.append("<head>\n");
        sb.append("  <meta charset=\"UTF-8\">\n");
        sb.append("  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n");
        sb.append("  <title>OpenClaw — Live Node Monitor</title>\n");
        sb.append("  <style>\n");
        sb.append("    :root { --bg: #0d1117; --surface: #161b22; --border: #30363d;\n");
        sb.append("            --text: #e6edf3; --green: #3fb950; --red: #f85149; --accent: #58a6ff; }\n");
        sb.append("    * { box-sizing: border-box; margin: 0; padding: 0; }\n");
        sb.append("    body { background: var(--bg); color: var(--text);\n");
        sb.append("           font-family: -apple-system, sans-serif; padding: 1.5rem; }\n");
        sb.append("    h1   { color: var(--accent); margin-bottom: 1rem; font-size: 1.2rem; }\n");
        sb.append("    canvas { display: block; border: 1px solid var(--border);\n");
        sb.append("             border-radius: 8px; background: var(--surface); }\n");
        sb.append("    #log { margin-top: 1rem; height: 140px; overflow-y: auto;\n");
        sb.append("           background: var(--surface); border: 1px solid var(--border);\n");
        sb.append("           border-radius: 8px; padding: .75rem; font-size: .78rem;\n");
        sb.append("           font-family: monospace; color: #8b949e; }\n");
        sb.append("    #log .err { color: var(--red); }\n");
        sb.append("    #log .ok  { color: var(--green); }\n");
        sb.append("  </style>\n");
        sb.append("</head>\n");
        sb.append("<body>\n");
        sb.append("  <h1>OpenClaw — Live Node Monitor</h1>\n");
        sb.append("  <canvas id=\"canvas\" width=\"640\" height=\"220\"></canvas>\n");
        sb.append("  <div id=\"log\"></div>\n");
        sb.append("\n");
        sb.append("  <script>\n");
        sb.append("    /* HTML5 Canvas — animated node topology */\n");
        sb.append("    const canvas = document.getElementById(\"canvas\");\n");
        sb.append("    const ctx    = canvas.getContext(\"2d\");\n");
        sb.append("    const log    = document.getElementById(\"log\");\n");
        sb.append("    const GATEWAY_URL = window.OPENCLAW_WS || \"ws://localhost:8080/ws\";\n");
        sb.append("\n");
        sb.append("    const nodes = [\n");
        sb.append("      { id: \"GW1\", x: 160, y: 110, status: \"unknown\" },\n");
        sb.append("      { id: \"GW2\", x: 480, y: 110, status: \"unknown\" },\n");
        sb.append("      { id: \"HUB\", x: 320, y:  55, status: \"ok\"      },\n");
        sb.append("    ];\n");
        sb.append("    const edges = [[0,2],[1,2]];\n");
        sb.append("\n");
        sb.append("    let pulse = 0;\n");
        sb.append("\n");
        sb.append("    function drawNode(n) {\n");
        sb.append("      const color = n.status === \"ok\" ? \"#3fb950\" : n.status === \"error\" ? \"#f85149\" : \"#8b949e\";\n");
        sb.append("      ctx.beginPath();\n");
        sb.append("      ctx.arc(n.x, n.y, 22 + (n.status === \"ok\" ? Math.sin(pulse) * 3 : 0), 0, Math.PI * 2);\n");
        sb.append("      ctx.strokeStyle = color;\n");
        sb.append("      ctx.lineWidth = 2;\n");
        sb.append("      ctx.stroke();\n");
        sb.append("      ctx.fillStyle = \"#161b22\";\n");
        sb.append("      ctx.fill();\n");
        sb.append("      ctx.fillStyle = color;\n");
        sb.append("      ctx.font = \"bold 11px monospace\";\n");
        sb.append("      ctx.textAlign = \"center\";\n");
        sb.append("      ctx.textBaseline = \"middle\";\n");
        sb.append("      ctx.fillText(n.id, n.x, n.y);\n");
        sb.append("    }\n");
        sb.append("\n");
        sb.append("    function drawEdge(a, b, active) {\n");
        sb.append("      ctx.beginPath();\n");
        sb.append("      ctx.moveTo(nodes[a].x, nodes[a].y);\n");
        sb.append("      ctx.lineTo(nodes[b].x, nodes[b].y);\n");
        sb.append("      ctx.strokeStyle = active ? \"#3fb95066\" : \"#30363d\";\n");
        sb.append("      ctx.lineWidth = active ? 2 : 1;\n");
        sb.append("      ctx.setLineDash(active ? [] : [4, 4]);\n");
        sb.append("      ctx.stroke();\n");
        sb.append("      ctx.setLineDash([]);\n");
        sb.append("    }\n");
        sb.append("\n");
        sb.append("    function render() {\n");
        sb.append("      ctx.clearRect(0, 0, canvas.width, canvas.height);\n");
        sb.append("      edges.forEach(([a, b]) => drawEdge(a, b, nodes[a].status === \"ok\" && nodes[b].status === \"ok\"));\n");
        sb.append("      nodes.forEach(drawNode);\n");
        sb.append("      pulse += 0.07;\n");
        sb.append("      requestAnimationFrame(render);\n");
        sb.append("    }\n");
        sb.append("    render();\n");
        sb.append("\n");
        sb.append("    function addLog(msg, type = \"\") {\n");
        sb.append("      const el = document.createElement(\"div\");\n");
        sb.append("      el.className = type;\n");
        sb.append("      el.textContent = `[${new Date().toLocaleTimeString()}] ${msg}`;\n");
        sb.append("      log.prepend(el);\n");
        sb.append("      if (log.children.length > 60) log.lastChild.remove();\n");
        sb.append("    }\n");
        sb.append("\n");
        sb.append("    /* HTML5 WebSocket — real-time gateway events */\n");
        sb.append("    function connectWS() {\n");
        sb.append("      const ws = new WebSocket(GATEWAY_URL);\n");
        sb.append("      ws.onopen  = () => { addLog(\"WebSocket connected\", \"ok\"); nodes[2].status = \"ok\"; };\n");
        sb.append("      ws.onclose = () => { addLog(\"WebSocket closed — retrying in 3s\", \"err\");\n");
        sb.append("                           nodes.forEach(n => n.status = \"error\");\n");
        sb.append("                           setTimeout(connectWS, 3000); };\n");
        sb.append("      ws.onerror = () => addLog(\"WebSocket error\", \"err\");\n");
        sb.append("      ws.onmessage = ({ data }) => {\n");
        sb.append("        try {\n");
        sb.append("          const { node, status, latency } = JSON.parse(data);\n");
        sb.append("          const n = nodes.find(n => n.id === node);\n");
        sb.append("          if (n) n.status = status;\n");
        sb.append("          addLog(`${node} — ${status} (${latency}ms)`, status === \"ok\" ? \"ok\" : \"err\");\n");
        sb.append("        } catch { addLog(data); }\n");
        sb.append("      };\n");
        sb.append("    }\n");
        sb.append("\n");
        sb.append("    /* HTML5 Server-Sent Events — fallback */\n");
        sb.append("    function connectSSE() {\n");
        sb.append("      const es = new EventSource(GATEWAY_URL.replace(\"ws\",\"http\").replace(\"/ws\",\"/events\"));\n");
        sb.append("      es.onmessage = ({ data }) => addLog(`SSE: ${data}`, \"ok\");\n");
        sb.append("      es.onerror   = () => addLog(\"SSE stream error\", \"err\");\n");
        sb.append("    }\n");
        sb.append("\n");
        sb.append("    /* HTML5 localStorage — persist last known state */\n");
        sb.append("    window.addEventListener(\"beforeunload\", () =>\n");
        sb.append("      localStorage.setItem(\"openclaw-nodes\", JSON.stringify(nodes)));\n");
        sb.append("    const saved = localStorage.getItem(\"openclaw-nodes\");\n");
        sb.append("    if (saved) JSON.parse(saved).forEach((s, i) => nodes[i].status = s.status);\n");
        sb.append("\n");
        sb.append("    \"WebSocket\" in window ? connectWS() : connectSSE();\n");
        sb.append("  </script>\n");
        sb.append("</body>\n");
        sb.append("</html>");

        return sb.toString();
    }

    private static void writeToFile(String outputPath, String content) throws IOException {
        Path path = Paths.get(outputPath);
        Files.createDirectories(path.getParent());
        try (BufferedWriter writer = Files.newBufferedWriter(path)) {
            writer.write(content);
        }
    }
}
