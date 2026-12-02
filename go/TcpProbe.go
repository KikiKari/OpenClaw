// abstraction-provenance: {"artifact_sha256": "64af99e33cd8593aa98c6bd419c5bbe0df610aa5755221da576db23e77af1882", "source_sha256": "c2b5c6193e772e1d85d1d38851933adae8efc85d22a8077ad5708434a5d6ad51", "target_language": "go"}
// TcpProbe.fs — portiert nach go
// Quelle: fsharp, OpenClaw@main:examples/TcpProbe.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"net"
	"time"
)

// OpenClaw TCP port probe (Go) — checks gateway nodes
func probe(host string, port int, timeoutMs int) bool {
	timeout := time.Duration(timeoutMs) * time.Millisecond
	conn, err := net.DialTimeout("tcp", fmt.Sprintf("%s:%d", host, port), timeout)
	if err != nil {
		return false
	}
	defer conn.Close()
	return true
}

func main() {
	nodes := [][2]interface{}{
		{"localhost", 8080},
		{"localhost", 8081},
	}

	for _, node := range nodes {
		host := node[0].(string)
		port := node[1].(int)
		status := "FAIL"
		if probe(host, port, 3000) {
			status = "OK  "
		}
		fmt.Printf("%s %s:%d\n", status, host, port)
	}
}
