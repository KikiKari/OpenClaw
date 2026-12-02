#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "8c9351d0bae787b235dd05b479c49485e82e4939a901d775182563c8b87aa6a7", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "ruby"}
# db_maintainer_adapted.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

#
# Database Maintainer Sub-Agent - Adapted for container
# Automated database maintenance with 30min checks, hourly backups (3 days retention),
# band tree command execution for important/openclaw-tree.txt
#

require 'digest'
require 'json'
require 'fileutils'
require 'pathname'
require 'securerandom'
require 'open3'

# Use the actual workspace path inside container
WORKSPACE = Pathname.new('/workspace/.openclaw/workspace')
DB_DIR = WORKSPACE.join('db')
BACKUP_DIR = DB_DIR.join('backups')
LOG_DIR = Pathname.new('/workspace/.openclaw/logs/db-maintainer')
IMPORTANT_DIR = Pathname.new('/workspace/.openclaw/important')

# Verzeichnisse erstellen
[BACKUP_DIR, LOG_DIR].each { |dir| FileUtils.mkdir_p(dir) }

class Logger
  # Einfacher Logger mit Datei-Ausgabe

  def initialize
    @today = Time.now.strftime('%Y-%m-%d')
    @log_file = LOG_DIR.join("#{@today}.log")
  end

  def log(level, message)
    timestamp = Time.now.strftime('%Y-%m-%d %H:%M:%S')
    line = "[#{timestamp}] [#{level}] #{message}"
    puts line
    File.open(@log_file, 'a') { |f| f.puts line }
  end

  def info(msg); log('INFO', msg); end
  def warn(msg); log('WARN', msg); end
  def error(msg); log('ERROR', msg); end
end

class DatabaseMaintainer
  def initialize
    @logger = Logger.new
    @state_file = DB_DIR.join('maintainer_state.json')
    @retention_days = 3 # 3 Tage Backup-Aufbewahrung
  end

  def load_state
    # Lädt letzten Check-Zustand
    if @state_file.exist?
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

  def save_state(state)
    # Speichert aktuellen Zustand
    File.write(@state_file, JSON.pretty_generate(state))
  end

  def get_file_hash(filepath)
    # Berechnet MD5-Hash einer Datei
    Digest::MD5.file(filepath).to_s
  rescue StandardError
    nil
  end

  def run_tree_command
    # Führt tree -a -L 6 auf workspace aus und gibt Ergebnis zurück
    begin
      stdout, stderr, status = Open3.capture3('tree', '-a', '-L', '6', WORKSPACE.to_s)
      if status.success?
        @logger.info('tree -a -L 6 erfolgreich ausgeführt')
        stdout
      else
        @logger.warn("tree command fehlgeschlagen: #{stderr}, fallback to Ruby implementation")
        ruby_tree
      end
    rescue Errno::ENOENT
      @logger.warn('tree command nicht gefunden, verwende Ruby Implementation')
      ruby_tree
    rescue StandardError => e
      @logger.error("tree command Exception: #{e}")
      ruby_tree
    end
  end

  def ruby_tree
    # Ruby implementation of tree -a -L 6
    lines = []
    max_depth = 6

    def walk(dir_path, prefix, depth, max_depth, lines)
      return if depth > max_depth

      begin
        entries = Dir.children(dir_path).sort_by(&:downcase).map { |name| dir_path.join(name) }
      rescue Errno::EACCES
        lines << "#{prefix}└── [Permission Denied]"
        return
      end

      entries.each_with_index do |entry, i|
        is_last = i == entries.length - 1
        connector = is_last ? '└── ' : '├── '
        lines << "#{prefix}#{connector}#{entry.basename}"

        if entry.directory? && depth < max_depth
          extension = is_last ? '    ' : '│   '
          walk(entry, "#{prefix}#{extension}", depth + 1, max_depth, lines)
        end
      end
    end

    lines << WORKSPACE.basename.to_s
    walk(WORKSPACE, '', 0, max_depth, lines)
    lines.join("\n")
  rescue StandardError => e
    @logger.error("Ruby tree implementation failed: #{e}")
    "Error generating tree: #{e}"
  end

  def update_tree_file(tree_output)
    # Schreibt tree-output in important/openclaw-tree.txt
    return false unless tree_output

    tree_file = IMPORTANT_DIR.join('openclaw-tree.txt')

    # Header mit Timestamp
    header = <<~HEADER
      # OpenClaw Workspace Tree
      # Generiert: #{Time.now.iso8601}
      # Befehl: tree -a -L 6 #{WORKSPACE}
      # Diese Datei wird automatisch von db-maintainer aktualisiert

    HEADER

    begin
      File.write(tree_file, header + tree_output)
      @logger.info("openclaw-tree.txt aktualisiert: #{tree_file}")
      true
    rescue StandardError => e
      @logger.error("Fehler beim Schreiben von openclaw-tree.txt: #{e}")
      false
    end
  end

  def scan_documentations
    # Scannt alle .md Dateien auf Änderungen
    docs = []

    ['*.md', '**/*.md'].each do |pattern|
      Dir.glob(WORKSPACE.join(pattern)).each do |md_file|
        path = Pathname.new(md_file)
        next unless path.file? && !path.symlink?

        relative_path = path.relative_path_from(WORKSPACE).to_s
        next if relative_path.include?('db/backups') || relative_path.include?('node_modules')

        docs << {
          'path' => relative_path,
          'hash' => get_file_hash(path),
          'mtime' => path.mtime.to_f
        }
      end
    end

    docs
  end

  def check_for_changes
    # Prüft auf Änderungen seit letztem Lauf
    state = load_state
    current_docs = scan_documentations

    changes = []
    current_hashes = {}

    current_docs.each do |doc|
      path = doc['path']
      current_hashes[path] = doc['hash']

      if state['file_hashes'].key?(path)
        changes << "CHANGED: #{path}" if state['file_hashes'][path] != doc['hash']
      else
        changes << "NEW: #{path}"
      end
    end

    # Prüfe auf gelöschte Dateien
    state['file_hashes'].each_key do |old_path|
      changes << "DELETED: #{old_path}" unless current_hashes.key?(old_path)
    end

    [changes, current_hashes]
  end

  def update_databases
    # Führt DB-Update-Scripts aus
    begin
      stdin, stdout, stderr, wait_thr = Open3.popen3('python3', WORKSPACE.join('scripts/update_docs_db.py').to_s)
      stdin.close

      Timeout.timeout(60) do
        wait_thr.join
      end

      if wait_thr.value.success?
        @logger.info('docs.db aktualisiert')
        true
      else
        @logger.error("DB-Update fehlgeschlagen: #{stderr.read}")
        false
      end
    rescue StandardError => e
      @logger.error("DB-Update Exception: #{e}")
      false
    end
  end

  def update_tree_db_v2
    # Führt tree_indexer_v2.py aus
    begin
      stdin, stdout, stderr, wait_thr = Open3.popen3('python3', WORKSPACE.join('scripts/tree_indexer_v2.py').to_s)
      stdin.close

      Timeout.timeout(120) do
        wait_thr.join
      end

      if wait_thr.value.success?
        @logger.info('tree.db v2 aktualisiert')
        true
      else
        @logger.error("Tree-DB v2 fehlgeschlagen: #{stderr.read}")
        false
      end
    rescue StandardError => e
      @logger.error("Tree-DB v2 Exception: #{e}")
      false
    end
  end

  def create_backup
    # Erstellt Backup beider Datenbanken
    timestamp = Time.now.strftime('%Y-%m-%d_%H-%M')

    %w[docs.db tree.db].each do |db_name|
      source = DB_DIR.join(db_name)
      next unless source.exist?

      backup_name = "#{timestamp}_#{db_name}.bak"
      backup_path = BACKUP_DIR.join(backup_name)
      FileUtils.cp(source, backup_path)
      @logger.info("Backup erstellt: #{backup_name}")
    end

    timestamp
  end

  def cleanup_old_backups
    # Löscht Backups älter als 3 Tage
    cutoff = Time.now - (@retention_days * 24 * 60 * 60)
    deleted = 0

    %w[docs.db tree.db].each do |db_name|
      backups = BACKUP_DIR.glob("*_#{db_name}.bak")

      backups.each do |backup|
        # Extrahiere Datum aus filename (Format: YYYY-MM-DD_HH-MM)
        begin
          parts = backup.basename.to_s.split('_')
          date_str = parts[0]
          time_str = parts[1]
          backup_time = Time.strptime("#{date_str}_#{time_str}", '%Y-%m-%d_%H-%M')

          if backup_time < cutoff
            backup.delete
            deleted += 1
            @logger.info("Altes Backup gelöscht: #{backup.basename}")
          end
        rescue StandardError
          @logger.warn("Konnte Backup-Datum nicht parsen: #{backup.basename}")
        end
      end
    end

    if deleted.zero?
      @logger.info('Keine alten Backups zum Löschen')
    else
      @logger.info("#{deleted} alte Backups gelöscht (< 3 Tage)")
    end
  end

  def run_cycle
    # Ein kompletter Wartungszyklus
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
      changes.first(10).each { |change| @logger.info("  - #{change}") }
      @logger.info("  ... und #{changes.length - 10} weitere") if changes.length > 10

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

    do_backup = if last_backup
                  last_backup_time = Time.iso8601(last_backup)
                  Time.now - last_backup_time >= 3600 # 1 hour in seconds
                else
                  true
                end

    if do_backup
      @logger.info('Erstelle stündliches Backup...')
      timestamp = create_backup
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
end

def main
  # Hauptfunktion
  maintainer = DatabaseMaintainer.new

  begin
    maintainer.run_cycle
  rescue StandardError => e
    maintainer.logger.error("CRITICAL ERROR: #{e}")
    exit(1)
  end
end

main if __FILE__ == $PROGRAM_NAME
