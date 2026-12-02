// abstraction-provenance: {"artifact_sha256": "0427be8341d1d63c057086185df6635f4ba2a4f67380b095fbe0a5639b846109", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "go"}
// GatewayRouter.fs — portiert nach go
// Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"fmt"
	"math/rand"
	"time"
)

// OpenClaw gateway router — upstream node selection (port of nginx-gateway)
var nodes = []string{"gateway1.openclaw.internal", "gateway2.openclaw.internal"}

func getNode() string {
	rand.Seed(time.Now().UnixNano())
	return nodes[rand.Intn(len(nodes))]
}

func main() {
	fmt.Printf("OpenClaw routing to: %s\n", getNode())
}
