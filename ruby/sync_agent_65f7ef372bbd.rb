#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "6dfb91e8709e390960f8acc0ce4b5189dbe4587d639cf6dedc1dfb8aaadc663b", "source_sha256": "b32d66307e1a3da0f8c6d75edd5baa6dc5d44def64694504db90e3150bc4ac19", "target_language": "ruby"}
# sync_agent.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway1:skills/clawhub-git-sync-agent/scripts/sync_agent.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

# -*- coding: utf-8 -*-
#
# Permanenter ClawHub ↔ Git Sync Agent
# Multi-Node fähig, stündliche Ausführung
#

require 'json'
require 'fileutils'
require 'pathname'
require 'digest'
require 'optparse'
require 'date'

# Import sync functions
$:.unshift('/home/openclaw/.openclaw/workspace/scripts')
require 'sync_clawhub_git'

CLAWHUB_DIR = Pathname.new("/home/openclaw/.openclaw/workspace/skills")
GIT_DIR = Pathname.new("/home/openclaw/.openclaw/workspace/git/skills")
STATE_FILE = Pathname.new("/home/openclaw/.openclaw/workspace/db/sync_state.json")

# Root directory for backups
BACKUP_ROOT = Pathname.new("/home/openclaw/.openclaw/workspace/backups/sync_agent")

def load_state
  """Lädt den Sync-State"""
  if STATE_FILE.exist?
    JSON.parse(STATE_FILE.read)
  else
    { "sync_history" => [], "pending" => [] }
  end
end

def save_state(state)
  """Speichert den Sync-State"""
  STATE_FILE.parent.mkpath
  STATE_FILE.write(JSON.pretty_generate(state))
end

def get_all_skills
  """Findet nur valide Skill-Verzeichnisse in beiden Verzeichnissen."""
  clawhub_skills = Set.new
  git_skills = Set.new

  if CLAWHUB_DIR.directory?
    CLAWHUB_DIR.children.each do |d|
      next unless d.directory? && !d.basename.to_s.start_with?('.', '_') && (d + "SKILL.md").file?
      clawhub_skills << d.basename.to_s
    end
  end

  if GIT_DIR.directory?
    GIT_DIR.children.each do |d|
      next unless d.directory? && !d.basename.to_s.start_with?('.', '_') && (d + "SKILL.md").file?
      git_skills << d.basename.to_s
    end
  end

  clawhub_skills.merge(git_skills)
  clawhub_skills.to_a
end

def init_git_repo(skill_path, skill_name)
  """Initialisiert Git-Repo wenn nötig"""
  git_dir = skill_path + ".git"
  unless git_dir.directory?
    Dir.chdir(skill_path) do
      system("git", "init", out: '/dev/null', err: '/dev/null')
      system("git", "add", ".", out: '/dev/null', err: '/dev/null')
      system("git", "commit", "-m", "Initial commit: #{skill_name} skill", out: '/dev/null', err: '/dev/null')
    end
    log("Git initialized for #{skill_name}")
  end
end

def backup_skill_dir(skill_path, skill_name)
  """Creates a timestamped tar.gz backup of a skill directory."""
  return unless skill_path.directory?

  timestamp = DateTime.now.strftime("%Y%m%d%H%M%S")
  backup_dir = BACKUP_ROOT + timestamp
  backup_dir.mkpath
  archive_name = "#{skill_name}_#{timestamp}.tar.gz"
  archive_path = backup_dir + archive_name

  # Erstelle tar.gz Archiv
  File.open(archive_path, 'wb') do |f|
    IO.popen(["tar", "-czf", "-", "-C", skill_path.dirname, skill_path.basename], "r") do |tar|
      f.write(tar.read)
    end
  end

  log("Backup created for #{skill_name} at #{archive_path}")
end

def get_hashes(skill_dir)
  """Erzeugt ein Dictionary von Datei-Hashes für einen Skill-Ordner."""
  hashes = {}
  skill_dir.find do |path|
    next if path.directory?
    next if path.to_s.include?('.git')

    rel_path = path.relative_path_from(skill_dir)
    hashes[rel_path.to_s] = get_file_hash(path)
  end
  hashes
end

def sync_skill_bidirectional(skill_name, dry_run: false)
  """Bidirektionale Synchronisation eines Skills"""
  clawhub_path = CLAWHUB_DIR + skill_name
  git_path = GIT_DIR + skill_name

  # Fall 1: Nur in ClawHub → zu Git
  if clawhub_path.directory? && !git_path.directory?
    log("NEW in ClawHub: #{skill_name} → syncing to Git")
    unless dry_run
      backup_skill_dir(clawhub_path, "#{skill_name}_clawhub")
    end
    if sync_to_git(skill_name, dry_run: dry_run)
      unless dry_run
        init_git_repo(git_path, skill_name)
      end
      return "synced_to_git"
    end

  # Fall 2: Nur in Git → zu ClawHub
  elsif git_path.directory? && !clawhub_path.directory?
    log("NEW in Git: #{skill_name} → syncing to ClawHub")
    unless dry_run
      backup_skill_dir(git_path, "#{skill_name}_git")
    end
    if sync_to_clawhub(skill_name, dry_run: dry_run)
      return "synced_to_clawhub"
    end

  # Fall 3: In beiden vorhanden → Vergleiche Timestamps
  elsif clawhub_path.directory? && git_path.directory?
    # --- MODIFIZIERTE LOGIK: Robusterer Datei-Hash-Vergleich ---

    # Stelle sicher, dass beide als gültige Skills validiert werden
    unless validate_skill(clawhub_path)
      log("Validation failed for ClawHub skill: #{skill_name}", "ERROR")
      return "error"
    end
    unless validate_skill(git_path)
      log("Validation failed for Git skill: #{skill_name}", "ERROR")
      return "error"
    end

    # Berechne Hashes für clawhub und git
    clawhub_hashes = get_hashes(clawhub_path)
    git_hashes = get_hashes(git_path)

    if clawhub_hashes != git_hashes
      log("Content difference detected for: #{skill_name}")

      # Einfache (aber oft ausreichende) Logik: Wenn clawhub neuer ist, lade hoch.
      # Für jetzt: Wenn sie sich unterscheiden, priorisieren wir ClawHub > Git
      # und aktualisieren Git.
      clawhub_mtime = clawhub_path.mtime
      git_mtime = git_path.mtime
      direction = clawhub_mtime >= git_mtime ? "to-git" : "to-clawhub"
      log("UPDATE: #{skill_name} → syncing #{direction}")
      unless dry_run
        backup_skill_dir(clawhub_path, "#{skill_name}_clawhub")
        backup_skill_dir(git_path, "#{skill_name}_git")
      end

      sync_method = direction == "to-git" ? method(:sync_to_git) : method(:sync_to_clawhub)
      if sync_method.call(skill_name, dry_run: dry_run)
        unless dry_run
          if direction == "to-git"
            Dir.chdir(git_path) do
              system("git", "add", ".", out: '/dev/null', err: '/dev/null')
              commit_msg = "Sync from ClawHub content diff: #{DateTime.now.strftime('%Y-%m-%d %H:%M')}"
              system("git", "commit", "-m", commit_msg, out: '/dev/null', err: '/dev/null')
            end
          end
        end
        return direction == "to-git" ? "updated_git" : "updated_clawhub"
      else
        log("Failed to sync #{skill_name} to Git after content diff", "ERROR")
        return "error"
      end
    else
      log("Content is identical for: #{skill_name}")
      return "no_change"
    end
  end

  "no_change"
end

def main
  """Hauptfunktion des Sync-Agents"""
  dry_run = false
  OptionParser.new do |opts|
    opts.banner = "Usage: sync_agent.rb [options]"
    opts.on('--dry-run', 'Perform a dry run without making changes.') do
      dry_run = true
    end
  end.parse!

  log("=== ClawHub ↔ Git Sync Agent gestartet ===")

  state = load_state
  all_skills = get_all_skills
  log("Gefundene Skills: #{all_skills.length}")

  results = {
    "synced_to_git" => [],
    "synced_to_clawhub" => [],
    "updated_git" => [],
    "updated_clawhub" => [],
    "no_change" => [],
    "errors" => []
  }

  all_skills.sort.each do |skill|
    begin
      result = sync_skill_bidirectional(skill, dry_run: dry_run)
      results[result] << skill
    rescue => e
      log("ERROR syncing #{skill}: #{e}", "ERROR")
      results["errors"] << skill
    end
  end

  # Zusammenfassung
  log("\n=== SYNC ZUSAMMENFASSUNG ===")
  log("Neu in Git: #{results['synced_to_git'].length} - #{results['synced_to_git']}")
  log("Neu in ClawHub: #{results['synced_to_clawhub'].length} - #{results['synced_to_clawhub']}")
  log("Git aktualisiert: #{results['updated_git'].length} - #{results['updated_git']}")
  log("ClawHub aktualisiert: #{results['updated_clawhub'].length} - #{results['updated_clawhub']}")
  log("Keine Änderung: #{results['no_change'].length}")
  log("Fehler: #{results['errors'].length} - #{results['errors']}")

  # Ein Dry-Run bleibt vollständig nicht-mutierend (abgesehen vom Audit-Log).
  unless dry_run
    state["sync_history"] ||= []
    state["sync_history"] << {
      "timestamp" => DateTime.now.iso8601,
      "results" => results
    }
    # Nur letzte 100 Einträge behalten
    state["sync_history"] = state["sync_history"][-100, 100] if state["sync_history"].length > 100
    save_state(state)
  end

  log("=== Sync Agent beendet ===\n")
end

main if __FILE__ == $0
