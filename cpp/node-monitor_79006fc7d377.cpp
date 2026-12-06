// abstraction-provenance: {"artifact_sha256": "c03a4a38a77f3b3d2f609127cdbfa1fcfaa593687aa2653957b49a2d6fbb31e5", "source_sha256": "ed59efd19fa280b88488d50ce98f4213a84c5f833eacd98c7cb448f570c805fe", "target_language": "cpp"}
// node-monitor.html — portiert nach cpp
// Quelle: html, OpenClaw@main:examples/node-monitor.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <ctime>
#include <iomanip>
#include <sstream>

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "Usage: " << argv[0] << " <output_file>" << std::endl;
        return 1;
    }

    const std::string filename = argv[1];
    std::ofstream file(filename);

    if (!file.is_open()) {
        std::cerr << "Error: Could not open file " << filename << std::endl;
        return 1;
    }

    // Get current time for log entry
    auto now = std::time(nullptr);
    auto tm = *std::localtime(&now);
    std::ostringstream oss;
    oss << std::put_time(&tm, "%H:%M:%S");
    const std::string currentTime = oss.str();

    file << "<!DOCTYPE html>\n";
    file << "<html lang=\"en\">\n";
    file << "<head>\n";
    file << "  <meta charset=\"UTF-8\">\n";
    file << "  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0\">\n";
    file << "  <title>OpenClaw — Live Node Monitor</title>\n";
    file << "  <style>\n";
    file << "    :root { --bg: #0d1117; --surface: #161b22; --border: #30363d;\n";
    file << "            --text: #e6edf3; --green: #3fb950; --red: #f85149; --accent: #58a6ff; }\n";
    file << "    * { box-sizing: border-box; margin: 0; padding: 0; }\n";
    file << "    body { background: var(--bg); color: var(--text);\n";
    file << "           font-family: -apple-system, sans-serif; padding: 1.5rem; }\n";
    file << "    h1   { color: var(--accent); margin-bottom: 1rem; font-size: 1.2rem; }\n";
    file << "    canvas { display: block; border: 1px solid var(--border);\n";
    file << "             border-radius: 8px; background: var(--surface); }\n";
    file << "    #log { margin-top: 1rem; height: 140px; overflow-y: auto;\n";
    file << "           background: var(--surface); border: 1px solid var(--border);\n";
    file << "           border-radius: 8px; padding: .75rem; font-size: .78rem;\n";
    file << "           font-family: monospace; color: #8b949e; }\n";
    file << "    #log .err { color: var(--red); }\n";
    file << "    #log .ok  { color: var(--green); }\n";
    file << "  </style>\n";
    file << "</head>\n";
    file << "<body>\n";
    file << "  <h1>OpenClaw — Live Node Monitor</h1>\n";
    file << "  <canvas id=\"canvas\" width=\"640\" height=\"220\"></canvas>\n";
    file << "  <div id=\"log\"></div>\n";
    file << "\n";
    file << "  <script>\n";
    file << "    /* HTML5 Canvas — animated node topology */\n";
    file << "    const canvas = document.getElementById(\"canvas\");\n";
    file << "    const ctx    = canvas.getContext(\"2d\");\n";
    file << "    const log    = document.getElementById(\"log\");\n";
    file << "    const GATEWAY_URL = window.OPENCLAW_WS || \"ws://localhost:8080/ws\";\n";
    file << "\n";
    file << "    const nodes = [\n";
    file << "      { id: \"GW1\", x: 160, y: 110, status: \"unknown\" },\n";
    file << "      { id: \"GW2\", x: 480, y: 110, status: \"unknown\" },\n";
    file << "      { id: \"HUB\", x: 320, y:  55, status: \"ok\"      },\n";
    file << "    ];\n";
    file << "    const edges = [[0,2],[1,2]];\n";
    file << "\n";
    file << "    let pulse = 0;\n";
    file << "\n";
    file << "    function drawNode(n) {\n";
    file << "      const color = n.status === \"ok\" ? \"#3fb950\" : n.status === \"error\" ? \"#f85149\" : \"#8b949e\";\n";
    file << "      ctx.beginPath();\n";
    file << "      ctx.arc(n.x, n.y, 22 + (n.status === \"ok\" ? Math.sin(pulse) * 3 : 0), 0, Math.PI * 2);\n";
    file << "      ctx.strokeStyle = color;\n";
    file << "      ctx.lineWidth = 2;\n";
    file << "      ctx.stroke();\n";
    file << "      ctx.fillStyle = \"#161b22\";\n";
    file << "      ctx.fill();\n";
    file << "      ctx.fillStyle = color;\n";
    file << "      ctx.font = \"bold 11px monospace\";\n";
    file << "      ctx.textAlign = \"center\";\n";
    file << "      ctx.textBaseline = \"middle\";\n";
    file << "      ctx.fillText(n.id, n.x, n.y);\n";
    file << "    }\n";
    file << "\n";
    file << "    function drawEdge(a, b, active) {\n";
    file << "      ctx.beginPath();\n";
    file << "      ctx.moveTo(nodes[a].x, nodes[a].y);\n";
    file << "      ctx.lineTo(nodes[b].x, nodes[b].y);\n";
    file << "      ctx.strokeStyle = active ? \"#3fb95066\" : \"#30363d\";\n";
    file << "      ctx.lineWidth = active ? 2 : 1;\n";
    file << "      ctx.setLineDash(active ? [] : [4, 4]);\n";
    file << "      ctx.stroke();\n";
    file << "      ctx.setLineDash([]);\n";
    file << "    }\n";
    file << "\n";
    file << "    function render() {\n";
    file << "      ctx.clearRect(0, 0, canvas.width, canvas.height);\n";
    file << "      edges.forEach(([a, b]) => drawEdge(a, b, nodes[a].status === \"ok\" && nodes[b].status === \"ok\"));\n";
    file << "      nodes.forEach(drawNode);\n";
    file << "      pulse += 0.07;\n";
    file << "      requestAnimationFrame(render);\n";
    file << "    }\n";
    file << "    render();\n";
    file << "\n";
    file << "    function addLog(msg, type = \"\") {\n";
    file << "      const el = document.createElement(\"div\");\n";
    file << "      el.className = type;\n";
    file << "      el.textContent = `[${new Date().toLocaleTimeString()}] ${msg}`;\n";
    file << "      log.prepend(el);\n";
    file << "      if (log.children.length > 60) log.lastChild.remove();\n";
    file << "    }\n";
    file << "\n";
    file << "    /* HTML5 WebSocket — real-time gateway events */\n";
    file << "    function connectWS() {\n";
    file << "      const ws = new WebSocket(GATEWAY_URL);\n";
    file << "      ws.onopen  = () => { addLog(\"WebSocket connected\", \"ok\"); nodes[2].status = \"ok\"; };\n";
    file << "      ws.onclose = () => { addLog(\"WebSocket closed — retrying in 3s\", \"err\");\n";
    file << "                           nodes.forEach(n => n.status = \"error\");\n";
    file << "                           setTimeout(connectWS, 3000); };\n";
    file << "      ws.onerror = () => addLog(\"WebSocket error\", \"err\");\n";
    file << "      ws.onmessage = ({ data }) => {\n";
    file << "        try {\n";
    file << "          const { node, status, latency } = JSON.parse(data);\n";
    file << "          const n = nodes.find(n => n.id === node);\n";
    file << "          if (n) n.status = status;\n";
    file << "          addLog(`${node} — ${status} (${latency}ms)`, status === \"ok\" ? \"ok\" : \"err\");\n";
    file << "        } catch { addLog(data); }\n";
    file << "      };\n";
    file << "    }\n";
    file << "\n";
    file << "    /* HTML5 Server-Sent Events — fallback */\n";
    file << "    function connectSSE() {\n";
    file << "      const es = new EventSource(GATEWAY_URL.replace(\"ws\",\"http\").replace(\"/ws\",\"/events\"));\n";
    file << "      es.onmessage = ({ data }) => addLog(`SSE: ${data}`, \"ok\");\n";
    file << "      es.onerror   = () => addLog(\"SSE stream error\", \"err\");\n";
    file << "    }\n";
    file << "\n";
    file << "    /* HTML5 localStorage — persist last known state */\n";
    file << "    window.addEventListener(\"beforeunload\", () =>\n";
    file << "      localStorage.setItem(\"openclaw-nodes\", JSON.stringify(nodes)));\n";
    file << "    const saved = localStorage.getItem(\"openclaw-nodes\");\n";
    file << "    if (saved) JSON.parse(saved).forEach((s, i) => nodes[i].status = s.status);\n";
    file << "\n";
    file << "    \"WebSocket\" in window ? connectWS() : connectSSE();\n";
    file << "  </script>\n";
    file << "</body>\n";
    file << "</html>\n";

    file.close();
    return 0;
}
