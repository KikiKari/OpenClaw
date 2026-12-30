// abstraction-provenance: {"artifact_sha256": "261ba6ed9df2d9b1b1b458f59d25b5a5f6d73f76c17e53e2981adb62c7627a24", "source_sha256": "833b9b3407253f0633b4ca1e3f4aabeeae9e12f988a6284998c237d004fca993", "target_language": "cpp"}
// doctor-install-switch-docker.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/doctor-install-switch-docker.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <functional>
#include <iostream>
#include <sstream>
#include <string>
#include <sys/stat.h>
#include <unistd.h>

#include <sys/wait.h>

#include <vector>

static const char* ROOT_DIR = nullptr;
static const char* DOCKER_E2E_LOGS_SCRIPT = nullptr;
static const char* IMAGE_NAME = "openclaw-doctor-install-switch-e2e";

static std::string run_logged(const std::string& cmd, const std::string& args)
{
    std::string full = cmd + " " + args;
    FILE* pipe = popen(full.c_str(), "r");
    if (!pipe) {
        std::cerr << "popen failed for: " << full << std::endl;
        return "";
    }
    std::ostringstream output;
    char buffer[4096];
    while (std::fgets(buffer, sizeof(buffer), pipe)) {
        output << buffer;
    }
    int status = pclose(pipe);
    if (WEXITSTATUS(status) != 0) {
        std::cerr << "Command failed with status " << WEXITSTATUS(status) << ": " << full << std::endl;
        return "";
    }
    return output.str();
}

static bool file_exists(const std::string& path)
{
    struct stat st;
    return stat(path.c_str(), &st) == 0 && S_ISREG(st.st_mode);
}

static std::string read_file(const std::string& path)
{
    std::ifstream file(path, std::ios::in | std::ios::binary);
    if (!file) {
        throw std::runtime_error("Failed to open file: " + path);
    }
    std::ostringstream output;
    output << file.rdbuf();
    return output.str();
}

static std::string trim(const std::string& input)
{
    const char* whitespace = " \t\r\n";
    size_t start = input.find_first_not_of(whitespace);
    if (start == std::string::npos) {
        return "";
    }
    size_t end = input.find_last_not_of(whitespace);
    return input.substr(start, end - start + 1);
}

static std::string extract_entrypoint(const std::string& unit_path)
{
    std::ifstream file(unit_path, std::ios::in);
    if (!file) {
        throw std::runtime_error("Failed to open unit file: " + unit_path);
    }
    std::string line;
    while (std::getline(file, line)) {
        if (line.compare(0, 10, "ExecStart=") == 0) {
            return line.substr(10);
        }
    }
    throw std::runtime_error("Missing ExecStart in " + unit_path);
}

static bool assert_entrypoint(const std::string& unit_path, const std::string& expected)
{
    std::string exec_line = extract_entrypoint(unit_path);
    if (exec_line.empty()) {
        std::cerr << "Missing ExecStart in " << unit_path << std::endl;
        return false;
    }
    size_t start = exec_line.find_first_not_of(" \t");
    if (start == std::string::npos) {
        std::cerr << "Missing ExecStart in " << unit_path << std::endl;
        return false;
    }
    std::string entrypoint = exec_line.substr(start);
    size_t quote_start = entrypoint.find('"');
    if (quote_start == std::string::npos) {
        std::cerr << "Expected entrypoint " << expected << ", got " << entrypoint << std::endl;
        return false;
    }
    size_t quote_end = entrypoint.find('"', quote_start + 1);
    if (quote_end == std::string::npos) {
        std::cerr << "Expected entrypoint " << expected << ", got " << entrypoint << std::endl;
        return false;
    }
    entrypoint = entrypoint.substr(quote_start + 1, quote_end - quote_start - 1);
    if (entrypoint != expected) {
        std::cerr << "Expected entrypoint " << expected << ", got " << entrypoint << std::endl;
        return false;
    }
    return true;
}

static bool run_command(const std::string& command, const std::string& home_dir, const std::string& user,
                       const std::string& install_log, const std::string& doctor_log,
                       const std::string& install_expected, const std::string& doctor_expected)
{
    std::string full_command = command + " >" + install_log + " 2>&1";
    FILE* pipe = popen(full_command.c_str(), "r");
    if (!pipe) {
        std::cerr << "popen failed for install: " << full_command << std::endl;
        return false;
    }
    std::ostringstream install_output;
    char buffer[4096];
    while (std::fgets(buffer, sizeof(buffer), pipe)) {
        install_output << buffer;
    }
    int status = pclose(pipe);
    if (WEXITSTATUS(status) != 0) {
        std::cerr << "Install command failed with status " << WEXITSTATUS(status) << ": " << full_command << std::endl;
        std::cerr << install_output.str();
        return false;
    }

    if (!file_exists(home_dir + "/.config/systemd/user/openclaw-gateway.service")) {
        std::cerr << "Missing unit file: " << home_dir + "/.config/systemd/user/openclaw-gateway.service" << std::endl;
        return false;
    }
    if (!assert_entrypoint(home_dir + "/.config/systemd/user/openclaw-gateway.service", install_expected)) {
        return false;
    }

    full_command = doctor_command + " >" + doctor_log + " 2>&1";
    pipe = popen(full_command.c_str(), "r");
    if (!pipe) {
        std::cerr << "popen failed for doctor: " << full_command << std::endl;
        return false;
    }
    std::ostringstream doctor_output;
    while (std::fgets(buffer, sizeof(buffer), pipe)) {
        doctor_output << buffer;
    }
    status = pclose(pipe);
    if (WEXITSTATUS(status) != 0) {
        std::cerr << "Doctor command failed with status " << WEXITSTATUS(status) << ": " << full_command << std::endl;
        std::cerr << doctor_output.str();
        return false;
    }

    return assert_entrypoint(home_dir + "/.config/systemd/user/openclaw-gateway.service", doctor_expected);
}

int main()
{
    if (!ROOT_DIR) {
        char buf[4096];
        ssize_t len = readlink("/proc/self/cwd", buf, sizeof(buf) - 1);
        if (len < 0) {
            len = getcwd(buf, sizeof(buf) - 1);
        }
        if (len < 0) {
            return 1;
        }
        buf[len] = '\0';
        std::string cwd = buf;
        size_t slash = cwd.find_last_of('/');
        if (slash != std::string::npos) {
            cwd = cwd.substr(0, slash + 1);
        }
        ROOT_DIR = cwd.c_str();
    }

    std::string docker_e2e_logs_path = std::string(ROOT_DIR) + "/scripts/lib/docker-e2e-logs.sh";
    if (!file_exists(docker_e2e_logs_path)) {
        std::cerr << "docker-e2e-logs.sh not found at " << docker_e2e_logs_path << std::endl;
        return 1;
    }

    std::string docker_e2e_logs = read_file(docker_e2e_logs_path);
    if (system(docker_e2e_logs.c_str()) != 0) {
        std::cerr << "Failed to source docker-e2e-logs.sh" << std::endl;
        return 1;
    }

    std::string docker_build_path = std::string(ROOT_DIR) + "/scripts/e2e/Dockerfile";
    if (!file_exists(docker_build_path)) {
        std::cerr << "Dockerfile not found at " << docker_build_path << std::endl;
        return 1;
    }

    std::string build_output = run_logged("docker build", "-t " + IMAGE_NAME + " -f " + docker_build_path + " " + ROOT_DIR);
    if (build_output.empty()) {
        std::cerr << "Failed to build Docker image" << std::endl;
        return 1;
    }

    std::cerr << "Building Docker image..." << std::endl;

    std::cerr << "Running doctor install switch E2E..." << std::endl;

    std::string npm_bin = "/tmp/openclaw-bin/systemctl";
    std::string loginctl = "/tmp/openclaw-bin/loginctl";
    std::string npm_log = "/tmp/openclaw-doctor-switch-npm-install.log";
    std::string npm_root = "/tmp/npm-prefix/lib/node_modules/openclaw";
    std::string npm_entry = "/tmp/npm-prefix/dist/index.mjs";
    std::string git_entry = "/app/dist/index.mjs";

    if (!file_exists(npm_entry)) {
        npm_entry = "/tmp/npm-prefix/dist/index.js";
    }
    if (!file_exists(git_entry)) {
        git_entry = "/app/dist/index.js";
    }
    std::string git_cli = "/app/openclaw.mjs";

    std::string home_dir = std::string("/tmp/openclaw-switch-npm-to-git.");
    std::string install_cmd = "npm_bin daemon install --force";
    std::string install_expected = npm_entry;
    std::string doctor_cmd = "node git_cli doctor --repair --force --yes";
    std::string doctor_expected = git_entry;

    std::string home_dir2 = std::string("/tmp/openclaw-switch-git-to-npm.");
    std::string install_cmd2 = "node git_cli daemon install --force";
    std::string install_expected2 = git_entry;
    std::string doctor_cmd2 = "npm_bin doctor --repair --force --yes";
    std::string doctor_expected2 = npm_entry;

    if (!run_command(install_cmd, home_dir, "testuser", install_log, doctor_log, install_expected, doctor_expected)) {
        return 1;
    }
    if (!run_command(install_cmd2, home_dir2, "testuser", install_log2, doctor_log2, install_expected2, doctor_expected2)) {
        return 1;
    }

    return 0;
}
