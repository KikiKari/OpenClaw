// abstraction-provenance: {"artifact_sha256": "8292d0823c93227bf01b420e69e0097afb4b4e9bccc0cdc76b4426cf94a30a02", "source_sha256": "ea0eb33b2baa2fe609d171d70b4b6f712df52229f647c3ac02833fc01d629d35", "target_language": "cpp"}
// gateway-dashboard.html — portiert nach cpp
// Quelle: html, OpenClaw@main:examples/gateway-dashboard.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <utility>
#include <vector>

namespace {

std::string escapeHtml(const std::string& value) {
    std::string out;
    out.reserve(value.size());
    for (char c : value) {
        switch (c) {
            case '&':  out += "&amp;";  break;
            case '<':  out += "&lt;";   break;
            case '>':  out += "&gt;";   break;
            case '"':  out += "&quot;"; break;
            default:   out += c;        break;
        }
    }
    return out;
}

bool isVoidElement(const std::string& tag) {
    static const std::vector<std::string> voids = {
        "area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr"
    };
    for (const std::string& v : voids) {
        if (v == tag) return true;
    }
    return false;
}

struct Node {
    enum class Kind { Element, Text, Raw };

    Kind kind = Kind::Element;
    std::string tag;
    std::string value;
    std::vector<std::pair<std::string, std::string>> attrs;
    std::vector<Node> children;

    Node& set(const std::string& name, const std::string& val) {
        attrs.emplace_back(name, val);
        return *this;
    }

    Node& append(Node child) {
        children.push_back(std::move(child));
        return *this;
    }
};

Node element(const std::string& tag) {
    Node n;
    n.kind = Node::Kind::Element;
    n.tag = tag;
    return n;
}

Node text(const std::string& value) {
    Node n;
    n.kind = Node::Kind::Text;
    n.value = value;
    return n;
}

Node raw(const std::string& value) {
    Node n;
    n.kind = Node::Kind::Raw;
    n.value = value;
    return n;
}

void render(const Node& node, std::ostream& out, int indent) {
    const std::string pad(static_cast<std::size_t>(indent), ' ');

    switch (node.kind) {
        case Node::Kind::Text:
            out << pad << escapeHtml(node.value) << '\n';
            break;

        case Node::Kind::Raw: {
            std::istringstream lines(node.value);
            std::string line;
            while (std::getline(lines, line)) {
                if (line.empty()) {
                    out << '\n';
                } else {
                    out << pad << line << '\n';
                }
            }
            break;
        }

        case Node::Kind::Element: {
            out << pad << '<' << node.tag;
            for (const auto& a : node.attrs) {
                out << ' ' << a.first << "=\"" << escapeHtml(a.second) << '"';
            }

            if (isVoidElement(node.tag)) {
                out << ">\n";
                break;
            }

            if (node.children.empty()) {
                out << "></" << node.tag << ">\n";
                break;
            }

            if (node.children.size() == 1 && node.children[0].kind == Node::Kind::Text) {
                out << '>' << escapeHtml(node.children[0].value)
                    << "</" << node.tag << ">\n";
                break;
            }

            out << ">\n";
            for (const Node& child : node.children) {
                render(child, out, indent + 2);
            }
            out << pad << "</" << node.tag << ">\n";
            break;
        }
    }
}

std::string scriptSource() {
    return
R"JS(const GATEWAY_URL = window.OPENCLAW_URL || "http://localhost:8080";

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
)JS";
}

Node makeGatewayCard(const std::string& id,
                     const std::string& title,
                     const std::string& endpoint) {
    Node card = element("div").set("class", "card").set("id", id);
    card.append(element("h2").append(text(title)));
    card.append(element("p").set("class", "endpoint").append(text(endpoint)));
    card.append(element("div").set("class", "status-dot"));
    return card;
}

Node buildDocument() {
    Node html = element("html").set("lang", "en");

    Node head = element("head");
    head.append(element("meta").set("charset", "UTF-8"));
    head.append(element("meta")
                    .set("name", "viewport")
                    .set("content", "width=device-width, initial-scale=1.0"));
    head.append(element("title").append(text("OpenClaw \u2014 Gateway Dashboard")));
    head.append(element("link")
                    .set("rel", "stylesheet")
                    .set("href", "gateway-styles.css"));
    html.append(std::move(head));

    Node body = element("body");

    Node header = element("header");
    header.append(element("h1").append(text("OpenClaw Cluster")));
    header.append(element("span")
                      .set("id", "cluster-status")
                      .set("class", "badge")
                      .append(text("Checking...")));
    body.append(std::move(header));

    Node main = element("main");

    Node grid = element("section").set("class", "grid");
    grid.append(makeGatewayCard("gw1", "Gateway 1", "gateway1.openclaw.internal"));
    grid.append(makeGatewayCard("gw2", "Gateway 2", "gateway2.openclaw.internal"));
    main.append(std::move(grid));

    Node metrics = element("section").set("class", "metrics");
    metrics.append(element("h2").append(text("Node Metrics")));

    Node table = element("table");

    Node thead = element("thead");
    Node headRow = element("tr");
    for (const char* column : {"Node", "Latency", "Requests", "Status"}) {
        headRow.append(element("th").append(text(column)));
    }
    thead.append(std::move(headRow));
    table.append(std::move(thead));

    Node tbody = element("tbody").set("id", "metrics-body");
    Node loadingRow = element("tr");
    loadingRow.append(element("td").set("colspan", "4").append(text("Loading...")));
    tbody.append(std::move(loadingRow));
    table.append(std::move(tbody));

    metrics.append(std::move(table));
    main.append(std::move(metrics));

    body.append(std::move(main));

    body.append(element("script").append(raw(scriptSource())));

    html.append(std::move(body));
    return html;
}

}  // namespace

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "Usage: " << argv[0] << " <output-file>\n";
        return 1;
    }

    std::ofstream out(argv[1], std::ios::binary);
    if (!out) {
        std::cerr << "Cannot open output file: " << argv[1] << '\n';
        return 1;
    }

    out << "<!DOCTYPE html>\n";
    render(buildDocument(), out, 0);
    out.flush();

    if (!out) {
        std::cerr << "Failed to write output file: " << argv[1] << '\n';
        return 1;
    }

    return 0;
}
