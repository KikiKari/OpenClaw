#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "680687b0942851650cdbb3612b5dbbd677431bd28163a0322d6311c92571c04b", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "powershell"}
# tt-live.sh — portiert nach powershell
# Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# tt-live.ps1 — TikTok LIVE monitor wrapper
# Separate browser-free SIGI/Webcast component; see workspace/TIKTOK-CURRENT.md.
#
# Dispatches subcommands to tt_live.py. The daemon subcommand is spawned in
# the background with Start-Job so it survives shell exit; check and url run in
# the foreground and pass through their exit codes.
#
# This wrapper is intentionally minimal. It does not parse subcommand flags;
# everything after the subcommand name is forwarded to tt_live.py untouched.

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

# Resolve script directory robustly
function Resolve-ScriptDir {
  $target = $MyInvocation.MyCommand.Path
  if (Get-Command Get-Item -ErrorAction SilentlyContinue) {
    $item = Get-Item $target -ErrorAction SilentlyContinue
    if ($item -and $item.Target) {
      $target = $item.Target
    }
  }
  Split-Path $target -Parent
}

$SCRIPT_DIR = Resolve-ScriptDir
$PY_CORE = Join-Path $SCRIPT_DIR "tt_live.py"

# Workspace root: env override or default. Mirrors tt_live.py's logic so the
# wrapper-managed log directory ends up under the same workspace.
$WORKSPACE = if ($env:TT_LIVE_WORKSPACE) { $env:TT_LIVE_WORKSPACE } else { Join-Path $HOME ".openclaw/workspace/tiktok-monitor" }
$LOG_DIR = Join-Path $WORKSPACE "logs"
$EVENTS_DIR = Join-Path $WORKSPACE "state/tt-live"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

function Write-Stderr {
  param([string]$Message)
  [Console]::Error.WriteLine($Message)
}

function Show-Usage {
  @"
Usage:
  tt-live.ps1 check  <username> [--room-info]
  tt-live.ps1 url    <username> [--verbose|-v] [--json]
  tt-live.ps1 daemon <username> [--hours N] [--poll-min M]
  tt-live.ps1 help | --help | -h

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
"@
}

function Require-Python {
  if (!(Get-Command python3 -ErrorAction SilentlyContinue)) {
    Write-Stderr "error: python3 not found on PATH"
    exit 2
  }
}

function Require-Core {
  if (!(Test-Path $PY_CORE)) {
    Write-Stderr "error: tt_live.py not found at: $PY_CORE"
    exit 2
  }
}

# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

if ($args.Count -eq 0) {
  $subcommand = ""
} else {
  $subcommand = $args[0]
}

switch ($subcommand) {
  "check" {
    Require-Python
    Require-Core
    $remainingArgs = $args | Select-Object -Skip 1
    & python3 $PY_CORE check @remainingArgs
    exit $LASTEXITCODE
  }

  "url" {
    Require-Python
    Require-Core
    $remainingArgs = $args | Select-Object -Skip 1
    & python3 $PY_CORE url @remainingArgs
    exit $LASTEXITCODE
  }

  "daemon" {
    Require-Python
    Require-Core

    if ($args.Count -lt 2) {
      Write-Stderr "error: daemon requires a username argument"
      Write-Stderr ""
      Show-Usage
      exit 2
    }

    # Capture username for the log filename only
    $USERNAME = $args[1]

    # Reject obviously malformed usernames
    if ($USERNAME -match "^-" -or $USERNAME -match "/" -or $USERNAME -match "\\" -or $USERNAME -eq "") {
      Write-Stderr "error: invalid username argument: $USERNAME"
      exit 2
    }

    # Create log directory
    if (!(Test-Path $LOG_DIR)) {
      New-Item -ItemType Directory -Path $LOG_DIR -Force | Out-Null
    }

    $TS = (Get-Date).ToUniversalTime().ToString("yyyyMMddTHHmmssZ")
    $LOG_FILE = Join-Path $LOG_DIR "daemon-$USERNAME-$TS.log"

    # Prepare arguments for python script
    $pythonArgs = @("daemon") + ($args | Select-Object -Skip 1)

    # Start background job
    $job = Start-Job -ScriptBlock {
      param($pyCore, $pythonArgs, $logFile)
      & python3 $pyCore @pythonArgs 2>&1 | Add-Content $logFile
    } -ArgumentList $PY_CORE, $pythonArgs, $LOG_FILE

    # Brief liveness probe
    Start-Sleep -Seconds 1
    $jobInfo = Get-Job -Id $job.Id
    if ($jobInfo.State -ne "Running") {
      Write-Stderr "error: daemon exited immediately. Check log:"
      Write-Stderr "  $LOG_FILE"
      exit 2
    }

    # Report what the sub-agent needs
    Write-Output "pid=$($job.Id)"
    Write-Output "username=$USERNAME"
    Write-Output "workspace=$WORKSPACE"
    Write-Output "log=$LOG_FILE"
    Write-Output "events_dir=$EVENTS_DIR"
    exit 0
  }

  {$_ -in "help", "-h", "--help", ""} {
    Show-Usage
    exit 0
  }

  default {
    Write-Stderr "error: unknown subcommand: $subcommand"
    Write-Stderr ""
    Show-Usage
    exit 2
  }
}
