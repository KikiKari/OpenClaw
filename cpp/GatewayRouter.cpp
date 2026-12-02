// abstraction-provenance: {"artifact_sha256": "1d251a84932e3eb0471e34bb1a81a835dc3afe8368d6075c2f43dfc8551bdad7", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "cpp"}
// GatewayRouter.fs — portiert nach cpp
// Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <random>
#include <string>

// OpenClaw gateway router — upstream node selection (port of nginx-gateway)
static const std::vector<std::string> nodes = { "gateway1.openclaw.internal", "gateway2.openclaw.internal" };

std::string getNode() {
    static std::random_device rd;
    static std::mt19937 gen(rd());
    std::uniform_int_distribution<> dis(0, nodes.size() - 1);
    return nodes[dis(gen)];
}

int main() {
    std::cout << "OpenClaw routing to: " << getNode() << std::endl;
    return 0;
}
