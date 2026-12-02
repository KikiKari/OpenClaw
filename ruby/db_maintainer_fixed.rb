#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "0a0dcd695051079b8dbb2866b7d0d47c09b19b826c9f1908ec5a4a9abe4dac00", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "ruby"}
# db_maintainer_fixed.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# Database Maintainer Sub-Agent
# Automatisierte Datenbank-Wartung mit 30-Minuten-Checks, stündlichen Backups
# (3 Tage Aufbewahrung), band tree command execution for important/openclaw-tree.txt

require 'json'
require 'digest'
require 'fileutils'
require 'open3'
require 'pathname'
require 'time'
require 'timeout'

WORKSPACE = File.expand_path('/workspace')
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
  attr_reader :logger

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
      {
        'last_check' => nil,
        'last_backup' => nil,
        'last_tree_update' => nil,
        'file_hashes' => {}
      }
    end
  end

  # Speichert aktuellen Zustand
  def save_state(state)
    File.open(@state_file, 'w') do |f|
      f.write(JSON.pretty_generate(state))
    end
  end

  # Berechnet MD5-Hash einer Datei
  def get_file_hash(filepath)
    Digest::MD5.hexdigest(File.binread(filepath))
  rescue StandardError
    nil
  end

  # Führt tree -a -L 6 auf workspace aus und gibt Ergebnis zurück
  def run_tree_command
    stdout, stderr, status = Timeout.timeout(60) do
      Open3.capture3('tree', '-a', '-L', '6', WORKSPACE)
    end

    if status.success?
      @logger.info('tree -a -L 6 erfolgreich ausgeführt')
      stdout
    else
      @logger.error("tree command fehlgeschlagen: #{stderr}")
      nil
    end
  rescue StandardError => e
    @logger.error("tree command Exception: #{e}")
    nil
  end

  # Schreibt tree-output in important/openclaw-tree.txt
  def update_tree_file(tree_output)
    return false if tree_output.nil? || tree_output.empty?

    tree_file = File.join(IMPORTANT_DIR, 'openclaw-tree.txt')

    # Header mit Timestamp
    header = <<~HEADER
      # OpenClaw Workspace Tree
      # Generiert: #{Time.now.iso8601}
      # Befehl: tree -a -L 6 #{WORKSPACE}
      # Diese Datei wird automatisch von db-maintainer aktualisiert

    HEADER

    begin
      File.open(tree_file, 'w') do |f|
        f.write(header)
        f.write(tree_output)
      end
      @logger.info("openclaw-tree.txt aktualisiert: #{tree_file}")
      true
    rescue StandardError => e
      @logger.error("Fehler beim Schreiben von openclaw-tree.txt: #{e}")
      false
    end
  end

  # Scannt alle .md Dateien auf Änderungen
  def scan_documentations
    docs = []

    ['*.md', '**/*.md'].each do |pattern|
      Dir.glob(File.join(WORKSPACE, pattern)).each do |md_path|
        next unless File.file?(md_path)
        next if File.symlink?(md_path)
        next if md_path.include?('db/backups') || md_path.include?('node_modules')

        docs << {
          'path' => relative_path(md_path),
          'hash' => get_file_hash(md_path),
          'mtime' => File.mtime(md_path).to_f
        }
      end
    end

    docs
  end

  # Prüft auf Änderungen seit letztem Lauf
  def check_for_changes
    state = load_state
    current_docs = scan_documentations

    changes = []
    current_hashes = {}

    current_docs.each do |doc|
      path = doc['path']
      current_hashes[path] = doc['hash']

      if !state['file_hashes'].key?(path)
        changes << "NEW: #{path}"
      elsif state['file_hashes'][path] != doc['hash']
        changes << "CHANGED: #{path}"
      end
    end

    # Prüfe auf gelöschte Dateien
    state['file_hashes'].each_key do |old_path|
      changes << "DELETED: #{old_path}" unless current_hashes.key?(old_path)
    end

    [changes, current_hashes]
  end

  # Führt DB-Update-Scripts aus
  def update_databases
    run_python_script(
      File.join(WORKSPACE, 'scripts', 'update_docs_db.py'),
      60,
      'docs.db aktualisiert',
      'DB-Update'
    )
  end

  # Führt tree_indexer_v2.py aus
  def update_tree_db_v2
    run_python_script(
      File.join(WORKSPACE, 'scripts', 'tree_indexer_v2.py'),
      120,
      'tree.db v2 aktualisiert',
      'Tree-DB v2'
    )
  end

  # Erstellt Backup beider Datenbanken
  def create_backup
    timestamp = Time.now.strftime('%Y-%m-%d_%H-%M')

    ['docs.db', 'tree.db'].each do |db_name|
      source = File.join(DB_DIR, db_name)
      next unless File.exist?(source)

      backup_name = "#{timestamp}_#{db_name}.bak"
      backup_path = File.join(BACKUP_DIR, backup_name)
      FileUtils.cp(source, backup_path)
      @logger.info("Backup erstellt: #{backup_name}")
    end

    timestamp
  end

  # Löscht Backups älter als 3 Tage
  def cleanup_old_backups
    cutoff = Time.now - (@retention_days * 86_400)
    deleted = 0

    ['docs.db', 'tree.db'].each do |db_name|
      backups = Dir.glob(File.join(BACKUP_DIR, "*_#{db_name}.bak"))

      backups.each do |backup|
        # Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
        begin
          name = File.basename(backup)
          parts = name.split('_')
          date_str = parts[0]
          time_str = parts[1]
          backup_time = Time.strptime("#{date_str}_#{time_str}", '%Y-%m-%d_%H-%M')

          if backup_time < cutoff
            File.delete(backup)
            deleted += 1
            @logger.info("Altes Backup gelöscht: #{name}")
          end
        rescue StandardError
          @logger.warn("Konnte Backup-Datum nicht parsen: #{File.basename(backup)}")
        end
      end
    end

    if deleted.zero?
      @logger.info('Keine alten Backups zum Löschen')
    else
      @logger.info("#{deleted} alte Backups gelöscht (< 3 Tage)")
    end
  end

  # Ein kompletter Wartungszyklus
  def run_cycle
    @logger.info('=' * 60)
    @logger.info('DB MAINTAINER CYCLE START')
    @logger.info('=' * 60)

    state = load_state

    # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    @logger.info('Führe tree -a -L 8 aus...')
    tree_output = run_tree_command
    if tree_output
      update_tree_file(tree_output)
      state['last_tree_update'] = Time.now.iso8601
    end

    # 2. tree.db aktualisieren (intern v2)
    @logger.info('Aktualisiere tree.db v2...')
    update_tree_db_v2

    # 3. Änderungen prüfen
    @logger.info('Prüfe auf Dokumentations-Änderungen...')
    changes, current_hashes = check_for_changes

    if changes.any?
      @logger.info("#{changes.length} Änderungen gefunden:")
      changes.first(10).each do |change|
        @logger.info("  - #{change}")
      end
      if changes.length > 10
        @logger.info("  ... und #{changes.length - 10} weitere")
      end

      # 4. docs.db aktualisieren
      @logger.info('Aktualisiere docs.db...')
      if update_databases
        state['last_check'] = Time.now.iso8601
        state['file_hashes'] = current_hashes
      end
    else
      @logger.info('Keine Dokumentations-Änderungen gefunden')
    end

    # 5. Prüfe ob Backup fällig (stündlich)
    last_backup = state['last_backup']

    do_backup =
      if last_backup
        last_backup_time = Time.iso8601(last_backup)
        Time.now - last_backup_time >= 3600
      else
        true
      end

    if do_backup
      @logger.info('Erstelle stündliches Backup...')
      create_backup
      state['last_backup'] = Time.now.iso8601

      # 6. Alte Backups aufräumen (3 Tage Retention)
      @logger.info('Räume alte Backups auf (3 Tage Retention)...')
      cleanup_old_backups
    else
      @logger.info('Backup nicht nötig (letztes < 1h)')
    end

    save_state(state)

    @logger.info('=' * 60)
    @logger.info('DB MAINTAINER CYCLE END')
    @logger.info('=' * 60)
  end

  private

  def relative_path(path)
    Pathname.new(path).relative_path_from(Pathname.new(WORKSPACE)).to_s
  end

  def run_python_script(script, timeout_seconds, success_message, failure_label)
    _stdout, stderr, status = Timeout.timeout(timeout_seconds) do
      Open3.capture3('python3', script)
    end

    if status.success?
      @logger.info(success_message)
      true
    else
      @logger.error("#{failure_label} fehlgeschlagen: #{stderr}")
      false
    end
  rescue StandardError => e
    @logger.error("#{failure_label} Exception: #{e}")
    false
  end
end

# Hauptfunktion
def main
  maintainer = DatabaseMaintainer.new

  begin
    maintainer.run_cycle
  rescue StandardError => e
    maintainer.logger.error("CRITICAL ERROR: #{e}")
    exit(1)
  end
end

main if __FILE__ == $PROGRAM_NAME
