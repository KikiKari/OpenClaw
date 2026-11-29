// abstraction-provenance: {"artifact_sha256": "5a30f90fb436a6cad8867ddd553cb8a79356b6276e1e8f18339489219fa2f19f", "source_sha256": "b00f64d55d344bbcc351ae7ade12137f0d9293b556aa0881ede43bef5bcb778b", "target_language": "cpp"}
// extract-tiktok-yt-dlp.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-yt-dlp.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <stdexcept>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <cstring>
#include <ctime>
#include <regex>
#include <fstream>
#include <sstream>
#include <iomanip>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

void emit_json(bool success, const std::string& method, const std::string& username,
               const std::string& url, const std::string& format, const std::string& error,
               const std::string& timestamp, const std::string& status) {
    json payload;
    if (!success) payload["success"] = false;
    else payload["success"] = true;
    if (!method.empty()) payload["method"] = method;
    if (!username.empty()) payload["username"] = username;
    if (!url.empty()) payload["url"] = url;
    if (!format.empty()) payload["format"] = format;
    if (!error.empty()) payload["error"] = error;
    if (!timestamp.empty()) payload["timestamp"] = timestamp;
    if (!status.empty()) payload["status"] = status;
    std::cerr << payload.dump(-1, ' ', false, json::error_handler_t::replace) << std::endl;
}

std::string exec_command(const std::string& cmd, int& exit_code, std::string& stderr_output) {
    std::array<char, 128> buffer;
    std::string result;
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    std::unique_ptr<FILE, decltype(&pclose)> pipe_ptr(pipe, pclose);

    int fd_stderr[2];
    if (pipe2(fd_stderr, O_CLOEXEC) == -1) {
        throw std::runtime_error("pipe2() failed!");
    }

    int saved_stderr = dup(STDERR_FILENO);
    if (saved_stderr == -1) {
        close(fd_stderr[0]);
        close(fd_stderr[1]);
        throw std::runtime_error("dup() failed!");
    }

    if (dup2(fd_stderr[1], STDERR_FILENO) == -1) {
        close(fd_stderr[0]);
        close(fd_stderr[1]);
        close(saved_stderr);
        throw std::runtime_error("dup2() failed!");
    }

    while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
        result += buffer.data();
    }

    exit_code = pclose(pipe_ptr.release());
    pipe_ptr.release();

    lseek(fd_stderr[0], 0, SEEK_SET);
    std::array<char, 128> err_buffer;
    ssize_t bytes_read;
    while ((bytes_read = read(fd_stderr[0], err_buffer.data(), err_buffer.size() - 1)) > 0) {
        err_buffer[bytes_read] = '\0';
        stderr_output += err_buffer.data();
    }

    dup2(saved_stderr, STDERR_FILENO);
    close(saved_stderr);
    close(fd_stderr[0]);
    close(fd_stderr[1]);

    return result;
}

std::string get_timestamp() {
    std::time_t t = std::time(nullptr);
    std::tm* utc_time = std::gmtime(&t);
    std::ostringstream oss;
    oss << std::put_time(utc_time, "%Y-%m-%dT%H:%M:%SZ");
    return oss.str();
}

bool file_exists(const std::string& name) {
    struct stat buffer;
    return (stat(name.c_str(), &buffer) == 0);
}

std::string create_temp_dir() {
    std::string pattern = "/tmp/tiktok-yt-dlp.XXXXXX";
    char* temp_dir = mkdtemp(&pattern[0]);
    if (temp_dir == nullptr) {
        throw std::runtime_error("Failed to create temporary directory");
    }
    return std::string(temp_dir);
}

double get_load_per_cpu() {
    double loadavg[3];
    if (getloadavg(loadavg, 3) == -1) {
        return 0.0;
    }
    long cpu_count = sysconf(_SC_NPROCESSORS_ONLN);
    if (cpu_count <= 0) cpu_count = 1;
    return loadavg[0] / static_cast<double>(cpu_count);
}

bool command_exists(const std::string& cmd) {
    std::string command = "which " + cmd + " > /dev/null 2>&1";
    return system(command.c_str()) == 0;
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <username> [format] [--json]" << std::endl;
        return 64;
    }

    std::string username_arg = argv[1];
    if (username_arg[0] == '@') {
        username_arg = username_arg.substr(1);
    }
    std::string format = (argc >= 3) ? argv[2] : "best";
    std::string json_flag = (argc >= 4) ? argv[3] : "";

    std::string timestamp = get_timestamp();
    std::string tmp_dir = create_temp_dir();

    std::atexit([&tmp_dir]() {
        std::string cmd = "rm -rf " + tmp_dir;
        system(cmd.c_str());
    });

    std::regex username_regex("^[A-Za-z0-9._]{1,24}$");
    if (!std::regex_match(username_arg, username_regex)) {
        std::cerr << "Invalid TikTok username" << std::endl;
        return 64;
    }

    std::vector<std::string> valid_formats = {
        "hls-origin/hls-pull/hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-origin/flv-hd/flv-ld",
        "hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld",
        "hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld",
        "hls-hd/hls-sd/hls-ld/flv-hd/flv-sd/flv-ld",
        "hls-sd/hls-ld/flv-sd/flv-ld",
        "hls-ld/flv-ld",
        "hls-origin/hls-hd/hls-sd/hls-ld/hls-pull/flv-origin/flv-hd/flv-ld"
    };

    bool valid_format = false;
    for (const auto& f : valid_formats) {
        if (format == f) {
            valid_format = true;
            break;
        }
    }

    if (!valid_format) {
        std::cerr << "Invalid yt-dlp format" << std::endl;
        return 64;
    }

    double load_per_cpu = get_load_per_cpu();
    const char* max_load_env = std::getenv("TIKTOK_MAX_LOAD_PER_CPU");
    double max_load = max_load_env ? std::stod(max_load_env) : 1.5;

    if (load_per_cpu > max_load) {
        emit_json(false, "yt-dlp", username_arg, "", format, "host overloaded", timestamp, "overloaded");
        return 75;
    }

    if (!command_exists("yt-dlp")) {
        emit_json(false, "yt-dlp", username_arg, "", format, "yt-dlp not installed", timestamp, "dependency_missing");
        return 2;
    }

    std::string live_url = "https://www.tiktok.com/@" + username_arg + "/live";
    std::string stdout_file = tmp_dir + "/stdout.json";
    std::string stderr_file = tmp_dir + "/stderr.log";

    std::string cmd = "yt-dlp --no-warnings --dump-single-json --skip-download --format \"" + format + "\" \"" + live_url + "\" >\"" + stdout_file + "\" 2>\"" + stderr_file + "\"";

    int exit_code = system(cmd.c_str());

    if (exit_code != 0) {
        std::ifstream err_file(stderr_file);
        std::string stderr_content((std::istreambuf_iterator<char>(err_file)),
                                    std::istreambuf_iterator<char>());
        err_file.close();

        std::string status = "technical_error";
        int code = 2;

        std::string lower_stderr = stderr_content;
        std::transform(lower_stderr.begin(), lower_stderr.end(), lower_stderr.begin(), ::tolower);
        if (lower_stderr.find("not currently live") != std::string::npos ||
            lower_stderr.find("no live cdn found") != std::string::npos ||
            lower_stderr.find("not available") != std::string::npos ||
            lower_stderr.find("private video") != std::string::npos) {
            status = "offline";
            code = 1;
        }

        if (stderr_content.length() > 1000) {
            stderr_content = stderr_content.substr(0, 1000);
        }

        emit_json(false, "yt-dlp", username_arg, "", format, stderr_content, timestamp, status);
        return code;
    }

    std::ifstream json_file(stdout_file);
    json data;
    try {
        json_file >> data;
    } catch (...) {
        emit_json(false, "yt-dlp", username_arg, "", format, "could not parse JSON", timestamp, "offline");
        return 1;
    }

    std::string url;
    std::vector<std::string> candidates;

    if (data.contains("url") && data["url"].is_string()) {
        candidates.push_back(data["url"]);
    }

    if (data.contains("formats") && data["formats"].is_array()) {
        for (const auto& item : data["formats"]) {
            if (item.is_object() && item.contains("url") && item["url"].is_string()) {
                candidates.push_back(item["url"]);
            }
        }
    }

    for (const auto& value : candidates) {
        std::string lower_value = value;
        std::transform(lower_value.begin(), lower_value.end(), lower_value.begin(), ::tolower);
        if (value.rfind("https://", 0) == 0 &&
            (lower_value.find(".m3u8") != std::string::npos || lower_value.find(".flv") != std::string::npos) &&
            lower_value.find("only_audio=1") == std::string::npos) {
            url = value;
            break;
        }
    }

    if (url.empty()) {
        emit_json(false, "yt-dlp", username_arg, "", format, "could not extract HTTPS video URL", timestamp, "offline");
        return 1;
    }

    if (json_flag == "--json") {
        emit_json(true, "yt-dlp", username_arg, url, format, "", timestamp, "live");
    } else {
        std::cout << url << std::endl;
    }

    return 0;
}
