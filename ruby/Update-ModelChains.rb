#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "827229ad6ace18d26ac886af2c0e6d37251ab9e9764f54c104edb6cc53094096", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "ruby"}
# Update-ModelChains.ps1 — portiert nach ruby
# Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
# Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

# frozen_string_literal: true

# Run in an administrative PowerShell on the Windows Docker host.
# Updates both running containers.
require 'open3'
require 'json'
require 'fileutils'
require 'digest'

revision = 'b75cb5653e29c7af7532473274d024e3f095a616'
expected = 'ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea'
directory = File.join(ENV['LOCALAPPDATA'] || Dir.home, 'AbstractionManager', 'model-chains')
FileUtils.mkdir_p(directory)

updater = File.join(directory, 'update-model-chains.py')
uri = "https://raw.githubusercontent.com/KikiKari/OpenClaw/#{revision}/abstraction-manager/container/update-model-chains.py"

# Download updater script
Open3.popen3("curl", "-sSL", uri) do |stdin, stdout, stderr, wait_thr|
  File.write(updater, stdout.read)
  exit_code = wait_thr.value.exitstatus
  raise "Failed to download updater script: #{stderr.read}" if exit_code != 0
end

# Verify checksum
actual_hash = Digest::SHA256.hexdigest(File.read(updater)).downcase
raise 'Updater checksum mismatch.' unless actual_hash == expected

def docker(*args)
  cmd = ['docker'] + args
  stdout_str, stderr_str, status = Open3.capture3(*cmd)
  unless status.success?
    raise "Docker failed: #{cmd.join(' ')}\nSTDERR: #{stderr_str}"
  end
  stdout_str
end

targets = %w[openclaw-node abstractions-manager]
containers = {}

targets.each do |name|
  inspect_output = docker('inspect', name)
  info = JSON.parse(inspect_output).first
  raise "#{name} is not running. Start the existing container and rerun." unless info['State']['Running']

  python_path = docker('exec', name, 'sh', '-c', 'command -v python3 || command -v python').strip
  raise "No Python in #{name}; nothing has been changed." if python_path.empty?

  containers[name] = { info: info, python: python_path.split("\n").first.strip }

  # Copy updater script to container
  docker('cp', updater, "#{name}:/tmp/update-model-chains.py")

  # Validate container
  puts docker('exec', '--user', '0', name, containers[name][:python], '/tmp/update-model-chains.py')
end

targets.each do |name|
  info = containers[name][:info]
  python = containers[name][:python]

  # Apply updates
  puts docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py', '--apply')

  report_path = File.join(directory, "#{name}-models.json")
  docker('cp', "#{name}:/tmp/abstraction-model-update.json", report_path)

  report = JSON.parse(File.read(report_path))
  build_dir = File.join(directory, "#{name}-image")
  FileUtils.mkdir_p(build_dir)

  dockerfile_lines = ["FROM #{info['Image']}"]
  index = 0

  report.each do |file|
    if file['backup']
      backup_path = File.join(directory, "#{name}-backup-#{index}.py")
      docker('cp', "#{name}:#{file['backup']}", backup_path)
    end

    mounted = info['Mounts'].any? do |mount|
      file['path'] == mount['Destination'] ||
        file['path'].start_with?(mount['Destination'].chomp('/') + '/')
    end

    unless mounted
      local_name = "model-#{index}.py"
      local_path = File.join(build_dir, local_name)
      docker('cp', "#{name}:#{file['path']}", local_path)

      copy_paths = JSON.generate([local_name, file['path']])
      dockerfile_lines << "COPY --chown=#{file['uid']}:#{file['gid']} --chmod=#{file['mode']} #{copy_paths}"
    end

    index += 1
  end

  if dockerfile_lines.size > 1
    image_tag = "local/#{name}:model-chains-#{expected[0, 12]}"
    File.write(File.join(build_dir, 'Dockerfile'), dockerfile_lines.join("\n"), mode: 'wb', encoding: 'UTF-8')
    puts docker('build', '--pull=false', '--tag', image_tag, build_dir)
    puts "Image for future recreation: #{image_tag}"
    puts "Use this image in the existing Compose/start configuration; current volume contents and container files are already updated."
  end

  # Recheck before restart
  _, _, status = Open3.capture3('docker', 'exec', '--user', '0', name, python, '/tmp/update-model-chains.py', '--idle')
  if status.success?
    puts docker('restart', '--timeout', '30', name)
  elsif status.exitstatus == 3
    puts "#{name} has active work; it will load the updated Python modules on its next worker/manager process. No restart performed."
  else
    raise "Could not recheck #{name} before restart."
  end

  puts docker('exec', '--user', '0', name, python, '/tmp/update-model-chains.py')
end

targets.each do |name|
  puts docker('exec', '--user', '0', name, containers[name][:python], '/tmp/update-model-chains.py', '--smoke')
end

puts "Reports: #{directory}"
puts 'No model weights were removed. The Windows Companion app was not modified.'
