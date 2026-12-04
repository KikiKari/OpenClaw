#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "c0cbdd37f93a732f0373dd70bd4d58c32d6dc2594ce05abf229314ace8c0800a", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "ruby"}
# db_maintainer_runner.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
# Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

# Database Maintainer Sub-Agent (Sandbox Edition)
# Geklont/modifiziert fuer Sandbox-Ausfuehrung mit find-fallback.

require 'fileutils'
require 'json'
require 'digest'
require 'time'
require 'find'

WORKSPACE = Pathname.new("/workspace")
DB_DIR = WORKSPACE + "db"
BACKUP_DIR = DB_DIR + "backups"
LOG_DIR = WORKSPACE + "logs" + "db-maintainer"
IMPORTANT_DIR = WORKSPACE + "important"

# Verzeichnisse erstellen
BACKUP_DIR.mkpath
LOG_DIR.mkpath

class Logger
  def initialize
    today = Time.now.strftime('%Y-%m-%d')
    @log_file = LOG_DIR + "#{today}.log"
  end

  def log(level, message)
    timestamp = Time.now.strftime('%Y-%m-%d %H:%M:%S')
    line = "[#{timestamp}] [#{level}] #{message}"
    puts line
    File.open(@log_file, 'a') { |f| f.write(line + "\n") }
  end

  def info(msg); log('INFO', msg); end
  def warn(msg); log('WARN', msg); end
  def error(msg); log('ERROR', msg); end
end

class DatabaseMaintainer
  def initialize
    @logger = Logger.new
    @state_file = DB_DIR + "maintainer_state.json"
    @retention_days = 3
  end

  def load_state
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
    File.open(@state_file, 'w') do |f|
      f.write(JSON.pretty_generate(state))
    end
  end

  def get_file_hash(filepath)
    begin
      Digest::MD5.hexdigest(File.binread(filepath))
    rescue
      nil
    end
  end

  def run_tree_command
    # Versuche zuerst tree
    begin
      result = `tree -a -L 6 #{WORKSPACE} 2>&1`
      if $?.success?
        @logger.info("tree -a -L 6 erfolgreich")
        return result
      end
    rescue
      # tree nicht gefunden oder Fehler
    end

    # Fallback: find
    @logger.info("tree nicht verfuegbar, verwende find-fallback")
    begin
      result = `find #{WORKSPACE} -maxdepth 6 \
        -not -path '*/node_modules/*' \
        -not -path '*/.git/*' \
        -not -path '*/db/backups/*' 2>&1`
      if $?.success?
        lines = []
        result.strip.split("\n").sort.each do |line|
          rel = line.sub(/^#{Regexp.escape(WORKSPACE.to_s)}\//, '')
          next if rel.empty?
          depth = rel.count('/')
          indent = '    ' * depth
          name = rel.split('/').last
          prefix = depth > 0 ? '├── ' : ''
          lines << "#{indent}#{prefix}#{name}"
        end
        return lines.join("\n")
      end
    rescue => e
      @logger.error("find-fallback Exception: #{e.message}")
    end
    nil
  end

  def update_tree_file(tree_output)
    return false unless tree_output
    tree_file = IMPORTANT_DIR + "openclaw-tree.txt"
    header = <<~HEADER
      # OpenClaw Workspace Tree
      # Generiert: #{Time.now.iso8601}
      # Befehl: tree -a -L 6 #{WORKSPACE} (find-fallback)
      # Diese Datei wird automatisch von db-maintainer aktualisiert

    HEADER
    begin
      File.write(tree_file, header + tree_output)
      @logger.info("openclaw-tree.txt aktualisiert: #{tree_file}")
      true
    rescue => e
      @logger.error("Fehler beim Schreiben von openclaw-tree.txt: #{e.message}")
      false
    end
  end

  def scan_documentations
    docs = []
    patterns = ['*.md', '**/*.md']
    patterns.each do |pattern|
      Dir.glob(pattern, base: WORKSPACE.to_s).each do |path|
        md_file = WORKSPACE + path
        next unless md_file.file? && !md_file.symlink?
        s = md_file.to_s
        next if s.include?('db/backups') || s.include?('node_modules') || s.include?('.openclaw/sandbox-skills')
        docs << {
          'path' => md_file.relative_path_from(WORKSPACE).to_s,
          'hash' => get_file_hash(md_file),
          'mtime' => md_file.mtime.to_i
        }
      end
    end
    docs
  end

  def check_for_changes
    state = load_state
    current_docs = scan_documentations
    changes = []
    current_hashes = {}
    current_docs.each do |doc|
      path = doc['path']
      current_hashes[path] = doc['hash']
      if state['file_hashes'][path].nil?
        changes << "NEW: #{path}"
      elsif state['file_hashes'][path] != doc['hash']
        changes << "CHANGED: #{path}"
      end
    end
    state['file_hashes'].each_key do |old_path|
      changes << "DELETED: #{old_path}" unless current_hashes.key?(old_path)
    end
    [changes, current_hashes]
  end

  def update_databases
    begin
      update_script = WORKSPACE + 'scripts' + 'update_docs_db.py'
      unless update_script.exist?
        @logger.warn("update_docs_db.py nicht gefunden: #{update_script}")
        return false
      end
      result = `python3 #{update_script} 2>&1`
      if $?.success?
        @logger.info("docs.db aktualisiert")
        true
      else
        @logger.error("DB-Update fehlgeschlagen: #{result}")
        false
      end
    rescue => e
      @logger.error("DB-Update Exception: #{e.message}")
      false
    end
  end

  def update_tree_db_v2
    begin
      tree_script = WORKSPACE + 'scripts' + 'tree_indexer_v2.py'
      unless tree_script.exist?
        @logger.warn("tree_indexer_v2.py nicht gefunden: #{tree_script}")
        return false
      end
      result = `python3 #{tree_script} 2>&1`
      if $?.success?
        @logger.info("tree.db v2 aktualisiert")
        true
      else
        @logger.error("Tree-DB v2 fehlgeschlagen: #{result}")
        false
      end
    rescue => e
      @logger.error("Tree-DB v2 Exception: #{e.message}")
      false
    end
  end

  def create_backup
    timestamp = Time.now.strftime('%Y-%m-%d_%H-%M')
    ['docs.db', 'tree.db'].each do |db_name|
      source = DB_DIR + db_name
      if source.exist?
        backup_name = "#{timestamp}_#{db_name}.bak"
        backup_path = BACKUP_DIR + backup_name
        FileUtils.cp(source, backup_path)
        @logger.info("Backup erstellt: #{backup_name}")
      end
    end
    timestamp
  end

  def cleanup_old_backups
    cutoff = Time.now - @retention_days * 86400
    deleted = 0
    ['docs.db', 'tree.db'].each do |db_name|
      BACKUP_DIR.glob("*_#{db_name}.bak").each do |backup|
        begin
          parts = backup.basename.to_s.split('_')
          date_str = parts[0]
          time_str = parts[1]
          backup_time = Time.parse("#{date_str}_#{time_str}")
          if backup_time < cutoff
            backup.unlink
            deleted += 1
            @logger.info("Altes Backup geloescht: #{backup.basename}")
          end
        rescue
          @logger.warn("Konnte Backup-Datum nicht parsen: #{backup.basename}")
        end
      end
    end
    if deleted == 0
      @logger.info("Keine alten Backups zum Loeschen")
    else
      @logger.info("#{deleted} alte Backups geloescht (< 3 Tage)")
    end
  end

  def run_cycle
    @logger.info("=" * 60)
    @logger.info("DB MAINTAINER CYCLE START")
    @logger.info("=" * 60)

    state = load_state

    # 1. Tree
    @logger.info("Fuehre tree/find aus...")
    tree_output = run_tree_command
    if tree_output
      update_tree_file(tree_output)
      state['last_tree_update'] = Time.now.iso8601
    end

    # 2. tree.db
    @logger.info("Aktualisiere tree.db v2...")
    update_tree_db_v2

    # 3. Changes
    @logger.info("Pruefe auf Dokumentations-Aenderungen...")
    changes, current_hashes = check_for_changes
    if changes.any?
      @logger.info("#{changes.length} Aenderungen gefunden:")
      changes.first(10).each { |c| @logger.info("  - #{c}") }
      @logger.info("  ... und #{changes.length - 10} weitere") if changes.length > 10
      @logger.info("Aktualisiere docs.db...")
      if update_databases
        state['last_check'] = Time.now.iso8601
        state['file_hashes'] = current_hashes
      end
    else
      @logger.info("Keine Dokumentations-Aenderungen gefunden")
    end

    # 4. Backup
    last_backup = state['last_backup']
    do_backup = if last_backup
                  last_backup_time = Time.parse(last_backup)
                  Time.now - last_backup_time >= 3600
                else
                  true
                end

    if do_backup
      @logger.info("Erstelle stuendliches Backup...")
      create_backup
      state['last_backup'] = Time.now.iso8601
      @logger.info("Raeume alte Backups auf (3 Tage Retention)...")
      cleanup_old_backups
    else
      @logger.info("Backup nicht noetig (letztes < 1h)")
    end

    save_state(state)

    @logger.info("=" * 60)
    @logger.info("DB MAINTAINER CYCLE END")
    @logger.info("=" * 60)
  end
end

def main
  maintainer = DatabaseMaintainer.new
  begin
    maintainer.run_cycle
  rescue => e
    maintainer.logger.error("CRITICAL ERROR: #{e.message}")
    exit 1
  end
end

main if __FILE__ == $0
