#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "4db80166399bdc976d9af6ac25619d49dbec0eee9a424565ad91e7a663eca7c3", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "ruby"}
# check_nodes.py — portiert nach ruby
# Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# Node-Status Checker - Prüft Verfügbarkeit aller Nodes

require 'json'
require 'open3'
require 'set'
require 'optparse'
require 'time'
require 'timeout'

# Node-Konfiguration (sollte aus config file geladen werden)
NODES = {
  'node1' => { 'always_available' => true,  'capacity' => 'medium', 'priority' => 3, 'description' => 'Gateway' },
  'node2' => { 'always_available' => false, 'capacity' => 'high',   'priority' => 1, 'description' => 'ARM Server' },
  'node3' => { 'always_available' => false, 'capacity' => 'medium', 'priority' => 4, 'description' => 'AMD Server' },
  'node4' => { 'always_available' => false, 'capacity' => 'low',    'priority' => 5, 'device' => 'Redmi Note 11S' },
  'node5' => { 'always_available' => false, 'capacity' => 'high',   'priority' => 2,
               'device' => 'openclaw-node5-abstractions (Lenovo)' },
  'node6' => { 'always_available' => false, 'device' => 'Lenovo (Docker)' }
}.freeze

NODE_NAMES = {
  'node2' => Set['openclaw-node2', 'arm64-node', 'v2202604104722449961',
                 'v2202604104722449961.taild25fea.ts.net', '100.82.198.122'],
  'node3' => Set['openclaw-node3', 'openclaw-node3.taild25fea.ts.net', '100.73.154.125'],
  'node4' => Set['openclaw-node4', 'redmi-note-11s', 'redmi-note-11s.taild25fea.ts.net', '100.94.134.39'],
  'node5' => Set['openclaw-node5-abstractions',
                 '7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202'],
  'node6' => Set['openclaw-node6']
}.freeze

def fetch_node_status
  # Liefert die gemappten OpenClaw-Verbindungsstatus; nil bedeutet gescheiterte Abfrage.
  begin
    stdout, _stderr, status = Timeout.timeout(10) do
      Open3.capture3('openclaw', 'nodes', 'status', '--json')
    end
    return nil unless status.success?

    payload = JSON.parse(stdout)
    return nil unless payload.is_a?(Hash) && payload['nodes'].is_a?(Array)

    states = {}
    NODE_NAMES.each_key { |node| states[node] = false }
    payload['nodes'].each do |item|
      next unless item.is_a?(Hash)

      names = %w[displayName nodeId remoteIp].map { |key| item[key].to_s.downcase }.to_set
      NODE_NAMES.each do |node, aliases|
        states[node] = true if !(names & aliases).empty? && item['connected'] == true
      end
    end
    states['node1'] = true # erfolgreiche Gateway-Statusanfrage
    states
  rescue Timeout::Error, SystemCallError, JSON::ParserError, TypeError
    nil
  end
end

def check_node_status(node_id, states = nil)
  # Liefert den aktuellen Verbindungsstatus; unbekannt, wenn die Abfrage scheitert.
  states = fetch_node_status if states.nil?
  return { 'id' => node_id, 'online' => false, 'available' => false,
           'response' => 'Status unbekannt' } if states.nil?

  online = !states.fetch(node_id, false).nil? && !!states.fetch(node_id, false)
  { 'id' => node_id, 'online' => online, 'available' => online,
    'response' => online ? 'Verbunden' : 'Nicht verbunden' }
end

def print_table(nodes_status)
  # Gibt Node-Status als Tabelle aus
  puts "\n#{'=' * 90}"
  puts format('%-8s %-12s %-12s %-10s %-10s %s', 'Node', 'Status', 'Verfügbar', 'Kapazität',
              'Priorität', 'Gerät/Beschreibung')
  puts '=' * 90

  nodes_status.each do |status|
    node_id = status['id']
    config = NODES[node_id]

    status_icon = status['online'] ? '🟢 Online' : '🔴 Offline'
    avail_icon = status['available'] ? '✅ Ja' : '❌ Nein'
    capacity = config.fetch('capacity', 'unknown')
    priority = config.fetch('priority', '-')
    device = config.fetch('device', config.fetch('description', ''))

    puts format('%-8s %-12s %-12s %-10s %-10s %s', node_id, status_icon, avail_icon,
                capacity, priority, device)
  end

  puts '=' * 90
  puts "\nGeprüft am: #{Time.now.strftime('%Y-%m-%d %H:%M:%S')}"
end

def print_json(nodes_status)
  # Gibt Node-Status als JSON aus
  output = {
    'timestamp' => Time.now.iso8601,
    'nodes' => {}
  }

  nodes_status.each do |status|
    node_id = status['id']
    output['nodes'][node_id] = {
      'status' => status,
      'config' => NODES[node_id]
    }
  end

  puts JSON.pretty_generate(output)
end

def main
  options = { format: 'table', save: nil }

  parser = OptionParser.new do |opts|
    opts.banner = 'Usage: check_nodes.rb [options]'
    opts.on('--format FORMAT', '-f FORMAT', %w[table json], 'Output format') do |value|
      options[:format] = value
    end
    opts.on('--save PATH', '-s PATH', 'Save to file') do |value|
      options[:save] = value
    end
  end
  parser.parse!(ARGV)

  puts '🔍 Prüfe Node-Status...'

  # Prüfe alle Nodes
  nodes_status = []
  NODES.keys.sort.each do |node_id|
    print "  → #{node_id}... "
    $stdout.flush
    status = check_node_status(node_id)
    nodes_status << status
    puts(status['online'] ? '✓' : '✗')
  end

  # Ausgabe
  if options[:format] == 'table'
    print_table(nodes_status)
  else
    print_json(nodes_status)
  end

  # Speichern
  if options[:save]
    output = {
      'timestamp' => Time.now.iso8601,
      'nodes' => nodes_status.map { |s| [s['id'], s] }.to_h
    }
    File.write(options[:save], JSON.pretty_generate(output))
    puts "\n💾 Gespeichert: #{options[:save]}"
  end

  # Zusammenfassung
  online_count = nodes_status.count { |s| s['online'] }
  puts "\n📊 Zusammenfassung: #{online_count}/#{nodes_status.length} Nodes online"
end

main if __FILE__ == $PROGRAM_NAME
