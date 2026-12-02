// abstraction-provenance: {"artifact_sha256": "e9a84bd8a56262618dcc3136548e15058d3c2ad5fe49798a1b44ff3f3e081af8", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "c"}
// GatewayRouter.fs — portiert nach c
// Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <time.h>

// OpenClaw gateway router — upstream node selection (port of nginx-gateway)
const char* nodes[] = {
    "gateway1.openclaw.internal",
    "gateway2.openclaw.internal"
};

const char* getNode() {
    int index = rand() % (sizeof(nodes) / sizeof(nodes[0]));
    return nodes[index];
}

int main() {
    srand((unsigned int)time(NULL));
    printf("OpenClaw routing to: %s\n", getNode());
    return 0;
}
