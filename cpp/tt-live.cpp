// abstraction-provenance: {"artifact_sha256": "4a77826678be43ce0872a7ea0e2d8c03ac4eb148a4623be5ee115047c1f865c8", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "cpp"}
// tt-live.sh — portiert nach cpp
// Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <cstdlib>
#include <unistd.h>
#include <sys/wait.h>
#include <chrono>
#include <thread>
#include <cstdio>
#include <memory>

namespace fs = std::filesystem;

// ---------------------------------------------------------------------------
// Paths
// ---------------------------------------------------------------------------

std::string resolve_script_dir(const char* argv0) {
    std::string target = argv0;
    char resolved_path[PATH_MAX];
    
    if (realpath(target.c_str(), resolved_path) != nullptr) {
        target = resolved_path;
    }
    
    return fs::path(target).parent_path().string();
}

const std::string SCRIPT_DIR = resolve_script_dir(std::getenv("_") ? std::getenv("_") : "");
const std::string PY_CORE = SCRIPT_DIR + "/tt_live.py";

// Workspace root: env override or default. Mirrors tt_live.py's logic so the
// wrapper-managed log directory ends up under the same workspace.
const std::string WORKSPACE = [](){
    const char* env = std::getenv("TT_LIVE_WORKSPACE");
    return env ? std::string(env) : std::string(std::getenv("HOME")) + "/.openclaw/workspace/tiktok-monitor";
}();
const std::string LOG_DIR = WORKSPACE + "/logs";
const std::string EVENTS_DIR = WORKSPACE + "/state/tt-live";

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

void err(const std::string& msg) {
    std::cerr << msg << std::endl;
}

void usage() {
    std::cout << 
R"(Usage:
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
)";
}

bool require_python() {
    int result = system("which python3 > /dev/null 2>&1");
    if (result != 0) {
        err("error: python3 not found on PATH");
        return false;
    }
    return true;
}

bool require_core() {
    if (!fs::exists(PY_CORE)) {
        err("error: tt_live.py not found at: " + PY_CORE);
        return false;
    }
    return true;
}

// ---------------------------------------------------------------------------
// Dispatch
// ---------------------------------------------------------------------------

int main(int argc, char* argv[]) {
    if (argc < 2) {
        usage();
        return 0;
    }

    std::string subcommand = argv[1];

    if (subcommand == "check") {
        if (!require_python() || !require_core()) {
            return 2;
        }
        
        std::vector<std::string> args;
        args.push_back("python3");
        args.push_back(PY_CORE);
        args.push_back("check");
        
        for (int i = 2; i < argc; ++i) {
            args.push_back(argv[i]);
        }
        
        std::string cmd = "";
        for (size_t i = 0; i < args.size(); ++i) {
            cmd += args[i];
            if (i < args.size() - 1) cmd += " ";
        }
        
        return std::system(cmd.c_str());
    }
    else if (subcommand == "url") {
        if (!require_python() || !require_core()) {
            return 2;
        }
        
        std::vector<std::string> args;
        args.push_back("python3");
        args.push_back(PY_CORE);
        args.push_back("url");
        
        for (int i = 2; i < argc; ++i) {
            args.push_back(argv[i]);
        }
        
        std::string cmd = "";
        for (size_t i = 0; i < args.size(); ++i) {
            cmd += args[i];
            if (i < args.size() - 1) cmd += " ";
        }
        
        return std::system(cmd.c_str());
    }
    else if (subcommand == "daemon") {
        if (!require_python() || !require_core()) {
            return 2;
        }
        
        if (argc < 3) {
            err("error: daemon requires a username argument");
            err("");
            usage();
            return 2;
        }
        
        // Capture username for the log filename only; do NOT consume it from $@
        // because tt_live.py daemon still expects it as the first positional.
        std::string USERNAME = argv[2];
        
        // Reject obviously malformed usernames so the log filename stays sane.
        // tt_live.py applies its own validation through TikTok's response.
        if (USERNAME.empty() || USERNAME[0] == '-' || USERNAME.find('/') != std::string::npos || USERNAME.find('\\') != std::string::npos) {
            err("error: invalid username argument: " + USERNAME);
            return 2;
        }
        
        fs::create_directories(LOG_DIR);
        
        // Get timestamp
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        char buffer[100];
        strftime(buffer, sizeof(buffer), "%Y%m%dT%H%M%SZ", gmtime(&time_t));
        std::string TS(buffer);
        
        std::string LOG_FILE = LOG_DIR + "/daemon-" + USERNAME + "-" + TS + ".log";
        
        // Fork process
        pid_t pid = fork();
        if (pid == 0) {
            // Child process
            // Redirect stdout and stderr to log file
            freopen(LOG_FILE.c_str(), "a", stdout);
            freopen(LOG_FILE.c_str(), "a", stderr);
            
            // Prepare arguments for exec
            std::vector<char*> args;
            args.push_back(const_cast<char*>("python3"));
            args.push_back(const_cast<char*>(PY_CORE.c_str()));
            args.push_back(const_cast<char*>("daemon"));
            
            for (int i = 2; i < argc; ++i) {
                args.push_back(argv[i]);
            }
            args.push_back(nullptr);
            
            execvp("python3", args.data());
            exit(1); // If execvp fails
        }
        else if (pid > 0) {
            // Parent process
            // Brief liveness probe: if the daemon failed to start (missing module,
            // syntax error, immediate fetch failure with exit 2) it'll be gone in
            // about a second. Wait briefly, then verify the process still exists.
            std::this_thread::sleep_for(std::chrono::seconds(1));
            
            int status;
            pid_t result = waitpid(pid, &status, WNOHANG);
            if (result == pid || result == -1) {
                err("error: daemon exited immediately. Check log:");
                err("  " + LOG_FILE);
                return 2;
            }
            
            // Report what the sub-agent / caller needs to find the daemon and its
            // outputs. The events file is named <sec_uid>.events inside EVENTS_DIR;
            // the sub-agent should run `tt-live.sh check <user>` to learn sec_uid.
            std::cout << "pid=" << pid << std::endl;
            std::cout << "username=" << USERNAME << std::endl;
            std::cout << "workspace=" << WORKSPACE << std::endl;
            std::cout << "log=" << LOG_FILE << std::endl;
            std::cout << "events_dir=" << EVENTS_DIR << std::endl;
            return 0;
        }
        else {
            err("error: failed to fork process");
            return 2;
        }
    }
    else if (subcommand == "help" || subcommand == "-h" || subcommand == "--help") {
        usage();
        return 0;
    }
    else {
        err("error: unknown subcommand: " + subcommand);
        err("");
        usage();
        return 2;
    }
    
    return 0;
}
