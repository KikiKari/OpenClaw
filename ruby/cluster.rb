#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "dc78f8cd39d894b68433660ca59af96f22eb991508ac72f16b093e44dd254edc", "source_sha256": "d273395243fc246e0a80abc9279dec1092f823c3ce3d8e63970024565a7391a2", "target_language": "ruby"}
# cluster.py — portiert nach ruby
# Quelle: python, OpenClaw@main:openclaw/cluster.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

require 'concurrent'
require_relative 'client'

class ClusterManager
  # Manages a pool of OpenClaw gateway nodes.

  def initialize(nodes)
    @nodes = nodes.map { |n| GatewayClient.new(n) }
  end

  def health_check
    check = lambda do |client|
      begin
        client.health
        { url: client.url, status: 'ok' }
      rescue => e
        { url: client.url, status: 'error', error: e.message }
      end
    end

    pool = Concurrent::ThreadPoolExecutor.new
    futures = @nodes.map { |node| pool.post(node, &check) }
    results = futures.map(&:value)
    pool.shutdown
    pool.wait_for_termination
    results
  end

  def broadcast(payload)
    @nodes.map { |n| n.send(payload) }
  end
end
