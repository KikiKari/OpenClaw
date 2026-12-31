// abstraction-provenance: {"artifact_sha256": "bf4b73b2215689ae30b9d402c301db002e03cf309b4253c9627d3726ff3d963f", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "go"}
// child.js — portiert nach go
// Quelle: javascript, Manager: child.js
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"os"
	"os/signal"
	"syscall"
	"time"
)

func main() {
	println("ready")

	keepAlive := time.NewTicker(time.Second)
	shutdown := func() {
		keepAlive.Stop()
		os.Exit(0)
	}

	signal.Notify(os.Interrupt, syscall.SIGINT)
	signal.Notify(os.Interrupt, syscall.SIGTERM)
	<-keepAlive.C
}
