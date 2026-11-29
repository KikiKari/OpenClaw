// abstraction-provenance: {"artifact_sha256": "64e1771bab1c9be9171ca659909346bfcffa5eb30eb4939403cbf65e10829dbf", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "go"}
// tt-live.sh — portiert nach go
// Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// tt-live.go — TikTok LIVE monitor wrapper
// Separate browser-free SIGI/Webcast component; see workspace/TIKTOK-CURRENT.md.
//
// Dispatches subcommands to tt_live.py. The daemon subcommand is spawned in
// the background with nohup so it survives shell exit; check and url run in
// the foreground and pass through their exit codes.
//
// This wrapper is intentionally minimal. It does not parse subcommand flags;
// everything after the subcommand name is forwarded to tt_live.py untouched.

package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

// ---------------------------------------------------------------------------
// Paths
// ---------------------------------------------------------------------------

func getScriptDir() string {
	exe, err := os.Executable()
	if err != nil {
		exe = os.Args[0]
	}
	dir := filepath.Dir(exe)
	abs, err := filepath.Abs(dir)
	if err != nil {
		return dir
	}
	return abs
}

var (
	scriptDir  = getScriptDir()
	pyCore     = filepath.Join(scriptDir, "tt_live.py")
	workspace  = getEnv("TT_LIVE_WORKSPACE", filepath.Join(os.Getenv("HOME"), ".openclaw/workspace/tiktok-monitor"))
	logDir     = filepath.Join(workspace, "logs")
	eventsDir  = filepath.Join(workspace, "state", "tt-live")
)

func getEnv(key, fallback string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return fallback
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

func err(msg string) {
	fmt.Fprintln(os.Stderr, msg)
}

func usage() {
	fmt.Print(`Usage:
  tt-live.sh check  <username> [--room-info]
  tt-live.sh url    <username> [--verbose|-v] [--json]
  tt-live.sh daemon <username> [--hours N] [--poll-min M]
  tt-live.sh help | --help | -h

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
`)
}

func requirePython() {
	if _, err := exec.LookPath("python3"); err != nil {
		err("error: python3 not found on PATH")
		os.Exit(2)
	}
}

func requireCore() {
	if _, err := os.Stat(pyCore); os.IsNotExist(err) {
		err(fmt.Sprintf("error: tt_live.py not found at: %s", pyCore))
		os.Exit(2)
	}
}

// ---------------------------------------------------------------------------
// Dispatch
// ---------------------------------------------------------------------------

func main() {
	if len(os.Args) < 2 {
		usage()
		os.Exit(0)
	}

	subcmd := os.Args[1]

	switch subcmd {
	case "check":
		requirePython()
		requireCore()
		args := append([]string{"check"}, os.Args[2:]...)
		runPython(args...)

	case "url":
		requirePython()
		requireCore()
		args := append([]string{"url"}, os.Args[2:]...)
		runPython(args...)

	case "daemon":
		requirePython()
		requireCore()

		if len(os.Args) < 3 {
			err("error: daemon requires a username argument")
			err("")
			usage()
			os.Exit(2)
		}

		username := os.Args[2]

		// Reject obviously malformed usernames
		if strings.HasPrefix(username, "-") || strings.ContainsAny(username, "/\\") || username == "" {
			err(fmt.Sprintf("error: invalid username argument: %s", username))
			os.Exit(2)
		}

		err := os.MkdirAll(logDir, 0755)
		if err != nil {
			err(fmt.Sprintf("error: failed to create log directory: %v", err))
			os.Exit(2)
		}

		ts := time.Now().UTC().Format("20060102T150405Z")
		logFile := filepath.Join(logDir, fmt.Sprintf("daemon-%s-%s.log", username, ts))

		cmdArgs := append([]string{"daemon"}, os.Args[2:]...)
		cmd := exec.Command("python3", append([]string{pyCore}, cmdArgs...)...)
		logF, err := os.OpenFile(logFile, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0644)
		if err != nil {
			err(fmt.Sprintf("error: failed to open log file: %v", err))
			os.Exit(2)
		}
		defer logF.Close()

		cmd.Stdout = logF
		cmd.Stderr = logF

		err = cmd.Start()
		if err != nil {
			err("error: failed to start daemon")
			err(fmt.Sprintf("  %s", logFile))
			os.Exit(2)
		}

		daemonPid := cmd.Process.Pid

		// Brief liveness probe
		time.Sleep(1 * time.Second)
		process, err := os.FindProcess(daemonPid)
		if err != nil || process.Signal(os.Signal(syscall.Signal(0))) != nil {
			err("error: daemon exited immediately. Check log:")
			err(fmt.Sprintf("  %s", logFile))
			os.Exit(2)
		}

		fmt.Printf("pid=%d\n", daemonPid)
		fmt.Printf("username=%s\n", username)
		fmt.Printf("workspace=%s\n", workspace)
		fmt.Printf("log=%s\n", logFile)
		fmt.Printf("events_dir=%s\n", eventsDir)
		os.Exit(0)

	case "help", "-h", "--help", "":
		usage()
		os.Exit(0)

	default:
		err(fmt.Sprintf("error: unknown subcommand: %s", subcmd))
		err("")
		usage()
		os.Exit(2)
	}
}

func runPython(args ...string) {
	cmd := exec.Command("python3", append([]string{pyCore}, args...)...)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	err := cmd.Run()
	if exitError, ok := err.(*exec.ExitError); ok {
		os.Exit(exitError.ExitCode())
	} else if err != nil {
		os.Exit(2)
	}
	os.Exit(0)
}
