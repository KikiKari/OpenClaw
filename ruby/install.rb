#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "4e606febc0b9c289f20681d7e85ba574f76f282e9821e381c19c33bfcbea8e4a", "source_sha256": "4a2907e2ea521dc1e81ebd6e57ee9ab2269d633101a5fe398c3b55dfc0d99040", "target_language": "ruby"}
# install.ps1 — portiert nach ruby
# Quelle: powershell, Manager: install.ps1
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

# OpenClaw Installer for Windows (Ruby)
# Usage: ruby install.rb
# Or: ruby install.rb --no-onboard

require "open3"
require "rbconfig"

ACCENT = "\e[38;2;255;77;77m"
SUCCESS = "\e[38;2;0;229;204m"
WARN = "\e[38;2;255;176;32m"
ERROR = "\e[38;2;230;57;70m"
MUTED = "\e[38;2;90;100;128m"
NC = "\e[0m"

def write_host(message = "", level = "info")
  prefix = case level
           when "success" then "#{SUCCESS}✓#{NC} "
           when "warn" then "#{WARN}!#{NC} "
           when "error" then "#{ERROR}✗#{NC} "
           else "#{MUTED}·#{NC} "
           end
  puts "#{prefix}#{message}"
end

def write_banner
  write_host
  write_host("#{ACCENT}  🦞 OpenClaw Installer#{NC}")
  write_host("#{MUTED}  All your chats, one OpenClaw.#{NC}")
  write_host
end

def windows?
  RbConfig::CONFIG["host_os"].match?(/mswin|mingw|cygwin/i)
end

def powershell_command
  %w[pwsh.exe powershell.exe pwsh powershell].find { |command| command_available?(command) }
end

def command_available?(command)
  extensions = windows? ? (ENV.fetch("PATHEXT", ".COM;.EXE;.BAT;.CMD").split(";") + [""]) : [""]
  ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).any? do |directory|
    extensions.any? { |extension| File.file?(File.join(directory, "#{command}#{extension}")) }
  end
end

def run_command(*command)
  output, status = Open3.capture2e(*command)
  [output, status.success?]
rescue StandardError => e
  [e.message, false]
end

def run_visible(*command)
  output, success = run_command(*command)
  print output unless output.empty?
  success
end

def execution_policy_status
  return { blocked: false, policy: nil } unless windows?

  shell = powershell_command
  return { blocked: false, policy: nil } unless shell

  output, success = run_command(shell, "-NoProfile", "-NonInteractive", "-Command", "Get-ExecutionPolicy")
  policy = output.strip
  blocked = success && %w[Restricted AllSigned].include?(policy)
  { blocked: blocked, policy: policy }
end

def ensure_execution_policy
  status = execution_policy_status
  return true unless status[:blocked]

  write_host("PowerShell execution policy is set to: #{status[:policy]}", level: "warn")
  write_host("This prevents scripts like npm.ps1 from running.", level: "warn")
  write_host

  shell = powershell_command
  if shell
    _output, success = run_command(
      shell, "-NoProfile", "-NonInteractive", "-Command",
      "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process -ErrorAction Stop"
    )
    if success
      write_host("Set execution policy to RemoteSigned for current process", level: "success")
      return true
    end
  end

  write_host("Could not automatically set execution policy", level: "error")
  write_host
  write_host("To fix this, run:")
  write_host("  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process")
  write_host
  write_host("Or run PowerShell as Administrator and execute:")
  write_host("  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine")
  false
end

def node_version
  output, success = run_command("node", "--version")
  return nil unless success

  version = output.strip.sub(/\Av/, "")
  version.empty? ? nil : version
end

def refresh_path
  return unless windows?

  shell = powershell_command
  return unless shell

  output, success = run_command(
    shell, "-NoProfile", "-NonInteractive", "-Command",
    "[Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')"
  )
  ENV["PATH"] = output.strip if success && !output.strip.empty?
end

def install_node
  write_host("Node.js not found")
  write_host("Installing Node.js...")

  if command_available?("winget")
    write_host("  Using winget...")
    _output, success = run_command(
      "winget", "install", "OpenJS.NodeJS.LTS",
      "--accept-package-agreements", "--accept-source-agreements"
    )
    if success
      refresh_path
      write_host("  Node.js installed via winget", level: "success")
      return true
    end
    write_host("  Winget install failed", level: "warn")
  end

  if command_available?("choco")
    write_host("  Using chocolatey...")
    _output, success = run_command("choco", "install", "nodejs-lts", "-y")
    if success
      refresh_path
      write_host("  Node.js installed via chocolatey", level: "success")
      return true
    end
    write_host("  Chocolatey install failed", level: "warn")
  end

  if command_available?("scoop")
    write_host("  Using scoop...")
    _output, success = run_command("scoop", "install", "nodejs-lts")
    if success
      refresh_path
      write_host("  Node.js installed via scoop", level: "success")
      return true
    end
    write_host("  Scoop install failed", level: "warn")
  end

  write_host("Could not install Node.js automatically", level: "error")
  write_host("Please install Node.js 22+ manually from: https://nodejs.org")
  false
end

def ensure_node
  version = node_version
  if version
    major = version.split(".").first.to_i
    if major >= 22
      write_host("Node.js v#{version} found", level: "success")
      return true
    end
    write_host("Node.js v#{version} found, but need v22+", level: "warn")
  end

  install_node
end

def git_version
  output, success = run_command("git", "--version")
  success && !output.strip.empty? ? output.strip : nil
end

def install_git
  write_host("Git not found")

  if command_available?("winget")
    write_host("  Installing Git via winget...")
    _output, success = run_command(
      "winget", "install", "Git.Git",
      "--accept-package-agreements", "--accept-source-agreements"
    )
    if success
      refresh_path
      write_host("  Git installed", level: "success")
      return true
    end
    write_host("  Winget install failed", level: "warn")
  end

  write_host("Please install Git for Windows from: https://git-scm.com", level: "error")
  false
end

def ensure_git
  version = git_version
  if version
    write_host("#{version} found", level: "success")
    true
  else
    install_git
  end
end

def explicit_package_install_spec?(target)
  return false if target.nil? || target.strip.empty?

  target.include?("://") ||
    target.include?("#") ||
    target.match?(/\A(?:file|github|git\+ssh|git\+https|git\+http|git\+file|npm):/)
end

def resolve_package_install_spec(target = "latest")
  trimmed = target.to_s.strip
  return "openclaw@latest" if trimmed.empty?
  return "github:openclaw/openclaw#main" if trimmed.downcase == "main"
  return trimmed if explicit_package_install_spec?(trimmed)

  "openclaw@#{trimmed}"
end

def install_openclaw_npm(target = "latest")
  install_spec = resolve_package_install_spec(target)
  write_host("Installing OpenClaw (#{install_spec})...")

  success = run_visible("npm", "install", "-g", install_spec, "--no-fund", "--no-audit")
  if success
    write_host("OpenClaw installed", level: "success")
    true
  else
    write_host("npm install failed", level: "error")
    false
  end
end

def install_openclaw_git(repo_dir, update:)
  write_host("Installing OpenClaw from git...")

  unless File.exist?(repo_dir)
    write_host("  Cloning repository...")
    run_visible("git", "clone", "https://github.com/openclaw/openclaw.git", repo_dir)
  end

  if update && File.exist?(repo_dir)
    write_host("  Updating repository...")
    run_visible("git", "-C", repo_dir, "pull", "--rebase")
  end

  unless command_available?("pnpm")
    write_host("  Installing pnpm...")
    run_visible("npm", "install", "-g", "pnpm")
  end

  write_host("  Installing dependencies...")
  run_visible("pnpm", "install", "--dir", repo_dir)

  write_host("  Building...")
  run_visible("pnpm", "--dir", repo_dir, "build")

  user_profile = ENV["USERPROFILE"] || Dir.home
  wrapper_dir = File.join(user_profile, ".local", "bin")
  FileUtils.mkdir_p(wrapper_dir)
  wrapper = <<~BAT
    @echo off
    node "%~dp0..\\openclaw\\dist\\entry.js" %*
  BAT
  File.binwrite(File.join(wrapper_dir, "openclaw.cmd"), wrapper.gsub("\n", "\r\n"))

  write_host("OpenClaw installed", level: "success")
  true
end

def add_to_path(path)
  return unless windows?

  shell = powershell_command
  return unless shell

  escaped_path = path.gsub("'", "''")
  script = <<~PS
    $currentPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($currentPath -notlike '*#{escaped_path}*') {
      [Environment]::SetEnvironmentVariable('Path', "$currentPath;#{escaped_path}", 'User')
      Write-Output 'added'
    }
  PS
  output, success = run_command(shell, "-NoProfile", "-NonInteractive", "-Command", script)
  write_host("Added #{path} to user PATH") if success && output.include?("added")
end

def npm_prefix
  output, success = run_command("npm", "config", "get", "prefix")
  success && !output.strip.empty? ? output.strip : nil
end

def parse_arguments(arguments)
  profile = ENV["USERPROFILE"] || Dir.home
  options = {
    install_method: "npm",
    tag: "latest",
    git_dir: File.join(profile, "openclaw"),
    no_onboard: false,
    no_git_update: false,
    dry_run: false
  }

  aliases = {
    "installmethod" => :install_method,
    "install-method" => :install_method,
    "tag" => :tag,
    "gitdir" => :git_dir,
    "git-dir" => :git_dir
  }
  switches = {
    "noonboard" => :no_onboard,
    "no-onboard" => :no_onboard,
    "nogitupdate" => :no_git_update,
    "no-git-update" => :no_git_update,
    "dryrun" => :dry_run,
    "dry-run" => :dry_run
  }

  index = 0
  while index < arguments.length
    argument = arguments[index]
    normalized = argument.sub(/\A--?/, "")
    name, inline_value = normalized.split("=", 2)
    key = name.downcase

    if switches.key?(key)
      options[switches[key]] = true
    elsif aliases.key?(key)
      value = inline_value
      unless value
        index += 1
        value = arguments[index]
      end
      raise ArgumentError, "Missing value for #{argument}" unless value

      options[aliases[key]] = value
    else
      raise ArgumentError, "Unknown argument: #{argument}"
    end
    index += 1
  end

  options
end

def main
  options = parse_arguments(ARGV)
  write_banner
  write_host("Windows detected", level: "success")

  unless ensure_execution_policy
    write_host
    write_host("Installation cannot continue due to execution policy restrictions", level: "error")
    exit 1
  end

  exit 1 unless ensure_node

  if options[:install_method] == "git"
    exit 1 unless ensure_git

    if options[:dry_run]
      write_host("[DRY RUN] Would install OpenClaw from git to #{options[:git_dir]}")
    else
      install_openclaw_git(options[:git_dir], update: !options[:no_git_update])
    end
  else
    unless ensure_git
      write_host("Git is required for npm installs. Please install Git and try again.", level: "warn")
    end

    if options[:dry_run]
      spec = resolve_package_install_spec(options[:tag])
      write_host("[DRY RUN] Would install OpenClaw via npm (#{spec})")
    elsif !install_openclaw_npm(options[:tag])
      exit 1
    end
  end

  prefix = npm_prefix
  add_to_path(prefix) if prefix

  if !options[:no_onboard] && !options[:dry_run]
    write_host
    write_host("Run 'openclaw onboard' to complete setup")
  end

  write_host
  write_host("🦞 OpenClaw installed successfully!", level: "success")
rescue ArgumentError => e
  warn e.message
  exit 2
end

require "fileutils"

main if $PROGRAM_NAME == __FILE__
