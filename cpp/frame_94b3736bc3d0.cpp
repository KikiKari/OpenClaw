// abstraction-provenance: {"artifact_sha256": "92fcd144d945aaf95891da36bfc837cb720ebf800e4dcc1c41530660622f10bd", "source_sha256": "b339455e9e618c836ccf2e3732e4fec9897f079730d8814eadb716e2459df453", "target_language": "cpp"}
// frame.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:skills/video-frames/scripts/frame.sh
// auch in: OpenClaw@gateway2:skills/video-frames/scripts/frame.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <cstdlib>
#include <unistd.h>
#include <sys/wait.h>

namespace fs = std::filesystem;

void usage() {
    std::cerr << R"(Usage:
  frame <video-file> [--time HH:MM:SS] [--index N] --out /path/to/frame.jpg

Examples:
  frame video.mp4 --out /tmp/frame.jpg
  frame video.mp4 --time 00:00:10 --out /tmp/frame-10s.jpg
  frame video.mp4 --index 0 --out /tmp/frame0.png
)";
    exit(2);
}

bool fileExists(const std::string& filename) {
    return fs::exists(filename) && fs::is_regular_file(filename);
}

std::string dirname(const std::string& path) {
    return fs::path(path).parent_path().string();
}

void runFFmpeg(const std::vector<std::string>& args) {
    std::vector<char*> argv;
    argv.reserve(args.size() + 1);
    
    for (const auto& arg : args) {
        argv.push_back(const_cast<char*>(arg.c_str()));
    }
    argv.push_back(nullptr);

    pid_t pid = fork();
    if (pid == 0) {
        execvp(argv[0], argv.data());
        std::cerr << "Failed to execute ffmpeg" << std::endl;
        exit(1);
    } else if (pid > 0) {
        int status;
        waitpid(pid, &status, 0);
        if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
            exit(1);
        }
    } else {
        std::cerr << "Failed to fork process" << std::endl;
        exit(1);
    }
}

int main(int argc, char* argv[]) {
    if (argc < 2 || std::string(argv[1]) == "-h" || std::string(argv[1]) == "--help") {
        usage();
    }

    std::string in = argv[1];
    
    std::string time;
    std::string index;
    std::string out;

    for (int i = 2; i < argc; ) {
        std::string arg = argv[i];
        if (arg == "--time") {
            if (i + 1 >= argc) {
                std::cerr << "Missing value for --time" << std::endl;
                usage();
            }
            time = argv[i + 1];
            i += 2;
        } else if (arg == "--index") {
            if (i + 1 >= argc) {
                std::cerr << "Missing value for --index" << std::endl;
                usage();
            }
            index = argv[i + 1];
            i += 2;
        } else if (arg == "--out") {
            if (i + 1 >= argc) {
                std::cerr << "Missing value for --out" << std::endl;
                usage();
            }
            out = argv[i + 1];
            i += 2;
        } else {
            std::cerr << "Unknown arg: " << arg << std::endl;
            usage();
        }
    }

    if (!fileExists(in)) {
        std::cerr << "File not found: " << in << std::endl;
        exit(1);
    }

    if (out.empty()) {
        std::cerr << "Missing --out" << std::endl;
        usage();
    }

    fs::create_directories(dirname(out));

    if (!index.empty()) {
        runFFmpeg({
            "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
            "-i", in,
            "-vf", "select=eq(n\\," + index + ")",
            "-vframes", "1",
            out
        });
    } else if (!time.empty()) {
        runFFmpeg({
            "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
            "-ss", time,
            "-i", in,
            "-frames:v", "1",
            out
        });
    } else {
        runFFmpeg({
            "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
            "-i", in,
            "-vf", "select=eq(n\\,0)",
            "-vframes", "1",
            out
        });
    }

    std::cout << out << std::endl;
    return 0;
}
