#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "93bf7ce20bcd69257f0034041d5ca05f2d98a454cd3e87e97f2b2e93f387bdc8", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "ruby"}
# backup_dbs.py — portiert nach ruby
# Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Backup docs.db and tree.db with timestamp into /workspace/db/backups
require 'fileutils'
require 'date'

workspace = ENV['OPENCLAW_WORKSPACE'] || '/workspace'
backup_dir = File.join(workspace, 'db', 'backups')

# Ensure backup_dir exists
FileUtils.mkdir_p(backup_dir)

timestamp = DateTime.now.strftime('%Y-%m-%d_%H-%M')

['docs.db', 'tree.db'].each do |db_name|
  src = File.join(workspace, db_name)
  if File.file?(src)
    dest = File.join(backup_dir, "#{timestamp}_#{db_name}.bak")
    FileUtils.cp(src, dest, preserve: true)
    puts "Backup created: #{dest}"
  else
    puts "Source db not found: #{src}"
  end
end
