#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "c78fe92cb147280970aa5d681a7ec33b5a2b15d6e8a09b1ad02b6b262caad8fb", "source_sha256": "bf5f42b163736e39ac6cc25962a1fa20d11c1e128ce31df62325be06a905b8bb", "target_language": "ruby"}
# db_maintainer_modified.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_modified.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# Database Maintainer Sub-Agent
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt

require 'json'
require 'digest'
require 'fileutils'
require 'open3'
require 'timeout'

# Updated workspace path for current sandbox environment
WORKSPACE = '/workspace'
DB_DIR = File.join(WORKSPACE, 'db')
BACKUP_DIR = File.join(DB_DIR, 'backups')
LOG_DIR = File.join(WORKSPACE, 'logs', 'db-maintainer')
IMPORTANT_DIR = File.join(WORKSPACE, 'important')

# Verzeichnisse erstellen
FileUtils.mkdir_p(BACKUP_DIR)
FileUtils.mkdir_p(LOG_DIR)

class Logger
  # Einfacher Logger mit Datei-Ausgabe

  def initialize
    today = Time.now.strftime('%Y-%m-%d')
    @log_file = File.join(LOG_DIR, "#{today}.log")
  end

  def log(level, message)
    timestamp = Time.now.strftime('%Y-%m-%d %H:%M:%S')
    line = "[#{timestamp}] [#{level}] #{message}"
    puts line
    File.open(@log_file, 'a') { |f| f.write(line + "\n") }
  end

  def info(msg)
    log('INFO', msg)
  end

  def warn(msg)
    log('WARN', msg)
  end

  def error(msg)
    log('ERROR', msg)
  end
end

class DatabaseMaintainer
  def initialize
    @logger = Logger.new
    @state_file = File.join(DB_DIR, 'maintainer_state.json')
    @retention_days = 3 # 3 Tage Backup-Aufbewahrung
  end

  # Lädt letzten Check-Zustand
  def load_state
    if File.exist?(@state_file)
      JSON.parse(File.read(@state_file))
    else
      { 'last_check' => nil, 'last_backup' => nil, 'last_tree_update' => nil, 'file_hashes' => {} }
    end
  end

  # Speichert aktuellen Zustand
  def save_state(state)
    File.write(@state_file, JSON.pretty_generate(state))
  end

  # Berechnet MD5-Hash einer Datei
  def get_file_hash(filepath)
    begin
      Digest::MD5.file(filepath).hexdigest
    rescue StandardError
      nil
    end
  end

  # Führt tree -a -L 8 auf workspace aus und gibt Ergebnis zurück
  def run_tree_command
    begin
      stdout, stderr, status = Timeout.timeout(60) do
        Open3.capture3('tree', '-a', '-L', '8', WORKSPACE)
      end
      if status.success?
        @logger.info('tree -a -L 8 erfolgreich ausgeführt')
        stdout
      else
        @logger.error("tree command fehlgeschlagen: #{stderr}")
        nil
      end
    rescue StandardError => e
      @logger.error("tree command fehlgeschlagen: #{e.message}")
      nil
    end
  end
end
