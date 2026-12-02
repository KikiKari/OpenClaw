// abstraction-provenance: {"artifact_sha256": "d3470561a7ef0be149737c4052590d2ab8a902135dfbd3cd00e624bede7f9397", "source_sha256": "ec46d2422a1951b63649349b697bfc9daa2ecb303d4ee7467faac94de87c4ab8", "target_language": "cpp"}
// cluster-health.pl — portiert nach cpp
// Quelle: perl5, OpenClaw@main:examples/cluster-health.pl
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <iomanip>

// Struktur für den Status eines Knotens
struct NodeStatus {
    std::string node;
    int code;
};

// Liste der Knotenstatus
std::vector<NodeStatus> statuses = {
    {"node1", 200},
    {"node2", 200},
    {"node3", 503},
    {"node4", 200}
};

// Gibt den Statusbericht aller Knoten aus
void report() {
    for (const auto& status : statuses) {
        std::cout << "node " << status.node << " -> HTTP " << status.code << std::endl;
    }
}

// Berechnet die Verfügbarkeit des Clusters in Prozent
int availability() {
    int total = statuses.size();
    int okCount = 0;
    
    for (const auto& status : statuses) {
        if (status.code == 200) {
            okCount++;
        }
    }
    
    return (100 * okCount) / total;
}

// Hauptfunktion
int main() {
    report();
    int p = availability();
    std::cout << "cluster availability: " << p << " %" << std::endl;
    return 0;
}
