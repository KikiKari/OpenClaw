#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "0547223012297af0ae92b0ca60f4fbc11e6ffbc6249b2d6cde35d161b3686cff", "source_sha256": "892119212006951803be1acaf07f1b8a5e812a5dea30f1b780f9d1d935ea8b4f", "target_language": "ruby"}
# GatewayRouter.fs — portiert nach ruby
# Quelle: fsharp, OpenClaw@main:examples/GatewayRouter.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw gateway router — upstream node selection (port of nginx-gateway)
nodes = ["gateway1.openclaw.internal", "gateway2.openclaw.internal"]

def get_node(nodes)
  nodes[Random.rand(nodes.length)]
end

puts "OpenClaw routing to: #{get_node(nodes)}"
