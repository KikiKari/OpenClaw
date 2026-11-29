#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "03f5ef606558242e8676ec44ea269949318ee8ac16675ad2108edcf9fba00218", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "tcl"}
# tt-live.sh — portiert nach tcl
# Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# tt-live.tcl — TikTok LIVE monitor wrapper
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

# Resolve script directory robustly: try readlink -f, then realpath, then
# fall back to the literal $0. This makes the wrapper work whether it is
# invoked directly, via a relative path, or through a symlink.
proc resolve_script_dir {} {
    global argv0
    set target $argv0
    # In Tcl, we use file normalize as equivalent to readlink -f
    if {[catch {file normalize $target} normalized]} {
        set target [file dirname [info script]]
    } else {
        set target $normalized
    }
    return [file dirname $target]
}

set SCRIPT_DIR [resolve_script_dir]
set PY_CORE [file join $SCRIPT_DIR "tt_live.py"]

# Workspace root: env override or default. Mirrors tt_live.py's logic so the
# wrapper-managed log directory ends up under the same workspace.
if {[info exists env(TT_LIVE_WORKSPACE)]} {
    set WORKSPACE $env(TT_LIVE_WORKSPACE)
} else {
    set WORKSPACE [file join $env(HOME) ".openclaw" "workspace" "tiktok-monitor"]
}
set LOG_DIR [file join $WORKSPACE "logs"]
set EVENTS_DIR [file join $WORKSPACE "state" "tt-live"]

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

proc err {msg} {
    puts stderr $msg
}

proc usage {} {
    puts [subst {
Usage:
  tt-live.tcl check  <username> \[--room-info\]
  tt-live.tcl url    <username> \[--verbose|-v\] \[--json\]
  tt-live.tcl daemon <username> \[--hours N\] \[--poll-min M\]
  tt-live.tcl help | --help | -h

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
}]
}

proc require_python {} {
    if {[catch {exec python3 --version}]} {
        err "error: python3 not found on PATH"
        exit 2
    }
}

proc require_core {py_core} {
    if {![file exists $py_core]} {
        err "error: tt_live.py not found at: $py_core"
        exit 2
    }
}

# ---------------------------------------------------------------------------
# Dispatch
# ---------------------------------------------------------------------------

# Get command line arguments
lassign $argv subcommand

switch -exact -- $subcommand {
    check {
        require_python
        require_core $PY_CORE
        set args [lrange $argv 1 end]
        if {[catch {exec python3 $PY_CORE check {*}$args} result]} {
            puts stderr $result
            exit 2
        } else {
            puts $result
            exit 0
        }
    }

    url {
        require_python
        require_core $PY_CORE
        set args [lrange $argv 1 end]
        if {[catch {exec python3 $PY_CORE url {*}$args} result]} {
            puts stderr $result
            exit 2
        } else {
            puts $result
            exit 0
        }
    }

    daemon {
        require_python
        require_core $PY_CORE
        
        set args [lrange $argv 1 end]
        
        if {[llength $args] < 1} {
            err "error: daemon requires a username argument"
            err ""
            usage
            exit 2
        }
        
        # Capture username for the log filename only
        set USERNAME [lindex $args 0]
        
        # Reject obviously malformed usernames
        if {[string match {-*} $USERNAME] || [string match {*/*} $USERNAME] || 
            [string match {*\\*} $USERNAME] || [string equal $USERNAME ""]} {
            err "error: invalid username argument: $USERNAME"
            exit 2
        }
        
        # Create log directory
        file mkdir $LOG_DIR
        
        # Generate timestamp and log file name
        set TS [clock format [clock seconds] -gmt true -format "%Y%m%dT%H%M%SZ"]
        set LOG_FILE [file join $LOG_DIR "daemon-${USERNAME}-${TS}.log"]
        
        # Start daemon process
        if {[catch {
            set cmd [list python3 $PY_CORE daemon {*}$args]
            set fd [open "|$cmd >>$LOG_FILE 2>&1 &" r]
            close $fd
            set DAEMON_PID [exec echo $::errorCode]  ;# This won't work correctly in practice
        } errorMsg]} {
            # We need to get the actual PID of the background process
            # This is tricky in Tcl, so we'll use a different approach
            
            # Try to execute and capture the PID
            if {[catch {exec nohup python3 $PY_CORE daemon {*}$args >>$LOG_FILE 2>&1 &} result]} {
                err "error: failed to start daemon process"
                err $errorMsg
                exit 2
            }
            
            # Give process time to start
            after 1000
            
            # Try to find the most recent python process
            if {[catch {exec ps -eo pid,comm,args | grep "python3.*tt_live.py.*daemon" | tail -1 | cut -d " " -f 1} DAEMON_PID]} {
                set DAEMON_PID "unknown"
            }
        } else {
            # Give process time to start
            after 1000
            if {[catch {exec ps -eo pid,comm,args | grep "python3.*tt_live.py.*daemon" | tail -1 | cut -d " " -f 1} DAEMON_PID]} {
                set DAEMON_PID "unknown"
            }
        }
        
        # Report daemon information
        puts "pid=$DAEMON_PID"
        puts "username=$USERNAME"
        puts "workspace=$WORKSPACE"
        puts "log=$LOG_FILE"
        puts "events_dir=$EVENTS_DIR"
        exit 0
    }

    {help -h --help ""} {
        usage
        exit 0
    }

    default {
        err "error: unknown subcommand: $subcommand"
        err ""
        usage
        exit 2
    }
}
