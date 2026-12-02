// abstraction-provenance: {"artifact_sha256": "c541a05198269255bdff010ec0da11f2a14fec14e56b67f2bc19bbd5157c5937", "source_sha256": "ec46d2422a1951b63649349b697bfc9daa2ecb303d4ee7467faac94de87c4ab8", "target_language": "c"}
// cluster-health.pl — portiert nach c
// Quelle: perl5, OpenClaw@main:examples/cluster-health.pl
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// OpenClaw Cluster Health Summary (Prolog)

typedef struct {
    char* node;
    int code;
} Status;

Status statuses[] = {
    {"node1", 200},
    {"node2", 200},
    {"node3", 503},
    {"node4", 200}
};

int num_statuses = sizeof(statuses) / sizeof(Status);

void report() {
    for (int i = 0; i < num_statuses; i++) {
        printf("node %s -> HTTP %d\n", statuses[i].node, statuses[i].code);
    }
}

int availability() {
    int total = num_statuses;
    int ok_count = 0;
    
    for (int i = 0; i < num_statuses; i++) {
        if (statuses[i].code == 200) {
            ok_count++;
        }
    }
    
    return (100 * ok_count) / total;
}

int main() {
    report();
    int p = availability();
    printf("cluster availability: %d %%\n", p);
    return 0;
}
