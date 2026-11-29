#!/usr/bin/env ruby
# abstraction-provenance: {"artifact_sha256": "00bfdfc3567d853902a94f6ff0b48f5cfa158efd5c40b747d34b1ebb7d79fb7e", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "ruby"}
# tt-live.sh — portiert nach ruby
# Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# tt-live.rb — TikTok LIVE monitor wrapper
# Separate browser-free SIGI/Webcast component; see workspace/TIKTOK-CURRENT.md.
#
# Dispatches subcommands to tt_live.py. The daemon subcommand is spawned in
# the background with nohup so it survives shell exit; check and url run in
# the foreground and pass through their exit codes.
#
# This wrapper is intentionally minimal. It does not parse subcommand flags;
# everything after the subcommand name is forwarded to tt_live.py untouched.

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

# Resolve script directory robustly: try File.realpath, then fall back to
# the literal __FILE__. This makes the wrapper work whether it is
# invoked directly, via a relative path, or through a symlink.
def resolve_script_dir
  target = File.expand_path(__FILE__)
  begin
    File.realpath(target)
  rescue
    target
  end
end

SCRIPT_DIR = File.dirname(resolve_script_dir)
PY_CORE = File.join(SCRIPT_DIR, 'tt_live.py')

# Workspace root: env override or default. Mirrors tt_live.py's logic so the
# wrapper-managed log directory ends up under the same workspace.
WORKSPACE = ENV['TT_LIVE_WORKSPACE'] || File.join(ENV['HOME'], '.openclaw', 'workspace', 'tiktok-monitor')
LOG_DIR = File.join(WORKSPACE, 'logs')
EVENTS_DIR = File.join(WORKSPACE, 'state', 'tt-live')

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def err(*args)
  STDERR.puts(*args)
end

def usage
  puts <<~EOF
    Usage:
      tt-live.rb check  <username> [--room-info]
      tt-live.rb url    <username> [--verbose|-v] [--json]
      tt-live.rb daemon <username> [--hours N] [--poll-min M]
      tt-live.rb help | --help | -h

    Subcommands:
      check    One-shot live status check; JSON to stdout.
               --room-info: when live, add an 'info' object (title, viewers, …).
               Exit 0 = live, 1 = offline, 2 = error.

      url      Resolve current m3u8 stream URL.
               Default: bare URL to stdout. --json: one JSON object
               {url, source, room_id, unique_id, nickname, info, qualities}.
               Exit 0 = ok, 1 = offline, 2 = error.

      daemon   Spawn a background daemon that polls the user for --hours hours
               (default 24) at --poll-min minute intervals (minimum 10).
               Prints pid, log path, workspace, and events dir to stdout.
               Exit 0 = spawned, 2 = spawn failed.

    Environment:
      TT_LIVE_WORKSPACE   Workspace root.
                          Default: ~/.openclaw/workspace/tiktok-monitor
  EOF
end

def require_python
  unless system('which python3 > /dev/null 2>&1')
    err 'error: python3 not found on PATH'
    exit 2
  end
end

def require_core
  unless File.exist?(PY_CORE)
    err "error: tt_live.py not found at: #{PY_CORE}"
    exit 2
  end
end

# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

subcommand = ARGV[0]

case subcommand

when 'check'
  require_python
  require_core
  ARGV.shift
  exec('python3', PY_CORE, 'check', *ARGV)

when 'url'
  require_python
  require_core
  ARGV.shift
  exec('python3', PY_CORE, 'url', *ARGV)

when 'daemon'
  require_python
  require_core
  ARGV.shift

  if ARGV.empty?
    err 'error: daemon requires a username argument'
    err ''
    usage
    exit 2
  end

  # Capture username for the log filename only; do NOT consume it from ARGV
  # because tt_live.py daemon still expects it as the first positional.
  USERNAME = ARGV[0]

  # Reject obviously malformed usernames so the log filename stays sane.
  # tt_live.py applies its own validation through TikTok's response.
  if USERNAME.start_with?('-') || USERNAME.include?('/') || USERNAME.include?('\\') || USERNAME.empty?
    err "error: invalid username argument: #{USERNAME}"
    exit 2
  end

  Dir.mkdir(LOG_DIR) unless Dir.exist?(LOG_DIR)

  TS = Time.now.utc.strftime('%Y%m%dT%H%M%SZ')
  LOG_FILE = File.join(LOG_DIR, "daemon-#{USERNAME}-#{TS}.log")

  # nohup + & for survive-after-shell-exit. Both stdout and stderr go to
  # the same log file. tt_live.py's structured events go to a separate
  # file: $EVENTS_DIR/<sec_uid>.events (sec_uid is resolved on first
  # scrape; the sub-agent looks it up via `tt-live.rb check`).
  pid = Process.spawn("nohup python3 \"#{PY_CORE}\" daemon #{ARGV.map { |arg| arg.include?(' ') ? "'#{arg}'" : arg }.join(' ')} >> \"#{LOG_FILE}\" 2>&1 &", pgroup: true)
  Process.detach(pid)

  # Brief liveness probe: if the daemon failed to start (missing module,
  # syntax error, immediate fetch failure with exit 2) it'll be gone in
  # about a second. Wait briefly, then verify the process still exists.
  sleep(1)
  begin
    Process.kill(0, pid)
  rescue Errno::ESRCH
    err 'error: daemon exited immediately. Check log:'
    err "  #{LOG_FILE}"
    exit 2
  end

  # Report what the sub-agent / caller needs to find the daemon and its
  # outputs. The events file is named <sec_uid>.events inside EVENTS_DIR;
  # the sub-agent should run `tt-live.rb check <user>` to learn sec_uid.
  puts "pid=#{pid}"
  puts "username=#{USERNAME}"
  puts "workspace=#{WORKSPACE}"
  puts "log=#{LOG_FILE}"
  puts "events_dir=#{EVENTS_DIR}"
  exit 0

when 'help', '-h', '--help', nil
  usage
  exit 0

else
  err "error: unknown subcommand: #{subcommand}"
  err ''
  usage
  exit 2

end
