// abstraction-provenance: {"artifact_sha256": "56c285465f96de121a6c98a5be8969ba168f869d47bfce090dda2227153acc72", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "cpp"}
// Update-ModelChains.ps1 — portiert nach cpp
// Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <vector>
#include <map>
#include <string>
#include <filesystem>
#include <cstdlib>
#include <stdexcept>
#include <iomanip>
#include <algorithm>
#include <array>
#include <memory>
#include <functional>

namespace fs = std::filesystem;

// Simple SHA-256 implementation (RFC 6234)
class SHA256 {
public:
    SHA256() { init(); }
    void update(const uint8_t* data, size_t len) {
        for (size_t i = 0; i < len; ++i) {
            buffer[buf_len++] = data[i];
            if (buf_len == 64) {
                transform(buffer);
                count[0] += 512;
                buf_len = 0;
            }
        }
    }
    std::string digest() {
        uint8_t padding[64] = {0x80};
        uint8_t final_count[8];
        for (int i = 0; i < 8; ++i) final_count[i] = (count[0] >> (56 - 8*i)) & 0xFF;
        size_t pad_len = (56 - buf_len - 1 + 64) % 64 + 1;
        update(padding, pad_len);
        update(final_count, 8);
        std::ostringstream oss;
        for (int i = 0; i < 8; ++i) oss << std::hex << std::setfill('0') << std::setw(8) << h[i];
        return oss.str();
    }
private:
    void init() {
        h[0] = 0x6a09e667;
        h[1] = 0xbb67ae85;
        h[2] = 0x3c6ef372;
        h[3] = 0xa54ff53a;
        h[4] = 0x510e527f;
        h[5] = 0x9b05688c;
        h[6] = 0x1f83d9ab;
        h[7] = 0x5be0cd19;
        count[0] = 0;
        buf_len = 0;
        memset(buffer, 0, sizeof(buffer));
    }
    void transform(const uint8_t block[64]) {
        uint32_t w[64];
        for (int i = 0; i < 16; ++i) {
            w[i] = (block[i*4] << 24) | (block[i*4+1] << 16) | (block[i*4+2] << 8) | block[i*4+3];
        }
        for (int i = 16; i < 64; ++i) {
            uint32_t s0 = rotr(w[i-15], 7) ^ rotr(w[i-15], 18) ^ (w[i-15] >> 3);
            uint32_t s1 = rotr(w[i-2], 17) ^ rotr(w[i-2], 19) ^ (w[i-2] >> 10);
            w[i] = w[i-16] + s0 + w[i-7] + s1;
        }
        uint32_t a = h[0], b = h[1], c = h[2], d = h[3];
        uint32_t e = h[4], f = h[5], g = h[6], hh = h[7];
        static const uint32_t k[64] = {
            0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
            0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
            0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
            0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
            0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
            0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
            0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
            0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
        };
        for (int i = 0; i < 64; ++i) {
            uint32_t s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
            uint32_t ch = (e & f) ^ ((~e) & g);
            uint32_t temp1 = hh + s1 + ch + k[i] + w[i];
            uint32_t s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
            uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
            uint32_t temp2 = s0 + maj;
            hh = g; g = f; f = e; e = d + temp1;
            d = c; c = b; b = a; a = temp1 + temp2;
        }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d;
        h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
    }
    static uint32_t rotr(uint32_t x, uint32_t n) {
        return (x >> n) | (x << (32 - n));
    }
    uint32_t h[8], count[1], buffer[64];
    size_t buf_len;
};

std::string sha256_file(const fs::path& path) {
    std::ifstream file(path, std::ios::binary);
    if (!file) throw std::runtime_error("Cannot open file: " + path.string());
    SHA256 sha;
    std::array<char, 4096> buf;
    while (file.read(buf.data(), buf.size())) {
        sha.update(reinterpret_cast<uint8_t*>(buf.data()), file.gcount());
    }
    sha.update(reinterpret_cast<uint8_t*>(buf.data()), file.gcount());
    return sha.digest();
}

std::string exec(const std::string& cmd) {
    std::array<char, 128> buffer;
    std::string result;
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(cmd.c_str(), "r"), pclose);
    if (!pipe) throw std::runtime_error("popen() failed!");
    while (fgets(buffer.data(), buffer.size(), pipe.get()) != nullptr) {
        result += buffer.data();
    }
    return result;
}

int system_cmd(const std::string& cmd) {
    int ret = std::system(cmd.c_str());
    return WIFEXITED(ret) ? WEXITSTATUS(ret) : -1;
}

std::string trim(const std::string& s) {
    size_t start = s.find_first_not_of(" \t\r\n");
    if (start == std::string::npos) return "";
    size_t end = s.find_last_not_of(" \t\r\n");
    return s.substr(start, end - start + 1);
}

std::string get_env(const std::string& name) {
    char* val = std::getenv(name.c_str());
    return val ? std::string(val) : "";
}

void run_docker(const std::vector<std::string>& args) {
    std::string cmd = "docker";
    for (const auto& arg : args) cmd += " " + arg;
    int ret = system_cmd(cmd);
    if (ret != 0) {
        throw std::runtime_error("Docker failed: " + args[0] + " " + args[1]);
    }
}

std::string docker_json(const std::vector<std::string>& args) {
    std::string cmd = "docker";
    for (const auto& arg : args) cmd += " " + arg;
    return exec(cmd);
}

int main() {
    try {
        std::string revision = "b75cb5653e29c7af7532473274d024e3f095a616";
        std::string expected = "ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea";
        std::string localappdata = get_env("LOCALAPPDATA");
        if (localappdata.empty()) {
            std::cerr << "LOCALAPPDATA environment variable not set." << std::endl;
            return 1;
        }
        fs::path directory = fs::path(localappdata) / "AbstractionManager" / "model-chains";
        fs::create_directories(directory);
        fs::path updater = directory / "update-model-chains.py";

        std::string url = "https://raw.githubusercontent.com/KikiKari/OpenClaw/" + revision + "/abstraction-manager/container/update-model-chains.py";
        std::string wget_cmd = "curl -sSfL -o \"" + updater.string() + "\" \"" + url + "\"";
        int curl_ret = std::system(wget_cmd.c_str());
        if (curl_ret != 0) {
            throw std::runtime_error("Failed to download update-model-chains.py");
        }

        std::string actual_hash = sha256_file(updater);
        std::transform(actual_hash.begin(), actual_hash.end(), actual_hash.begin(), ::tolower);
        if (actual_hash != expected) {
            throw std::runtime_error("Updater checksum mismatch.");
        }

        std::vector<std::string> targets = {"openclaw-node", "abstractions-manager"};
        std::map<std::string, std::map<std::string, std::string>> containers;

        // First pass: validate containers
        for (const auto& name : targets) {
            std::string inspect_cmd = "docker inspect " + name;
            std::string json = exec(inspect_cmd);
            if (json.empty() || json[0] != '[') {
                throw std::runtime_error("Failed to inspect container: " + name);
            }

            // Extract State.Running (naive JSON parsing)
            bool running = false;
            size_t state_pos = json.find("\"State\"");
            if (state_pos != std::string::npos) {
                size_t running_pos = json.find("\"Running\"", state_pos);
                if (running_pos != std::string::npos) {
                    size_t true_pos = json.find("true", running_pos);
                    size_t false_pos = json.find("false", running_pos);
                    if (true_pos != std::string::npos && (false_pos == std::string::npos || true_pos < false_pos)) {
                        running = true;
                    }
                }
            }
            if (!running) {
                throw std::runtime_error(name + " is not running. Start the existing container and rerun.");
            }

            // Find python path
            std::string exec_cmd = "docker exec " + name + " sh -c 'command -v python3 || command -v python'";
            std::string python_path = exec(exec_cmd);
            python_path = trim(python_path);
            if (python_path.empty()) {
                throw std::runtime_error("No Python in " + name + "; nothing has been changed.");
            }

            containers[name]["info"] = json;
            containers[name]["python"] = python_path;

            // Copy updater to container
            std::string cp_cmd = "docker cp \"" + updater.string() + "\" " + name + ":/tmp/update-model-chains.py";
            int cp_ret = std::system(cp_cmd.c_str());
            if (cp_ret != 0) {
                throw std::runtime_error("Failed to copy updater to container " + name);
            }

            // Validate container
            std::string validate_cmd = "docker exec --user 0 " + name + " " + python_path + " /tmp/update-model-chains.py";
            int validate_ret = std::system(validate_cmd.c_str());
            if (validate_ret != 0) {
                throw std::runtime_error("Validation failed for container " + name);
            }
        }

        // Second pass: apply updates
        for (const auto& name : targets) {
            const auto& info_json = containers[name]["info"];
            const auto& python = containers[name]["python"];

            // Apply update
            std::string apply_cmd = "docker exec --user 0 " + name + " " + python + " /tmp/update-model-chains.py --apply";
            std::system(apply_cmd.c_str());

            // Copy report
            fs::path report_path = directory / (name + "-models.json");
            std::string cp_report_cmd = "docker cp " + name + ":/tmp/abstraction-model-update.json \"" + report_path.string() + "\"";
            std::system(cp_report_cmd.c_str());

            // Parse report (naive JSON parsing)
            std::ifstream report_file(report_path);
            if (!report_file) {
                throw std::runtime_error("Cannot open report file: " + report_path.string());
            }
            std::stringstream buffer;
            buffer << report_file.rdbuf();
            std::string report_content = buffer.str();

            fs::path build_dir = directory / (name + "-image");
            fs::create_directories(build_dir);

            std::vector<std::string> dockerfile_lines;
            // Extract image name from inspect JSON
            size_t image_pos = info_json.find("\"Image\"");
            if (image_pos != std::string::npos) {
                size_t start = info_json.find('"', image_pos + 7);
                size_t end = info_json.find('"', start + 1);
                if (start != std::string::npos && end != std::string::npos) {
                    dockerfile_lines.push_back("FROM " + info_json.substr(start + 1, end - start - 1));
                }
            }

            // Parse report array entries
            size_t idx = 0;
            size_t pos = 0;
            while ((pos = report_content.find("{", pos)) != std::string::npos) {
                size_t end_obj = report_content.find("}", pos);
                if (end_obj == std::string::npos) break;
                std::string obj = report_content.substr(pos, end_obj - pos + 1);
                pos = end_obj + 1;

                // Extract fields
                auto extract_str = [&](const std::string& key) -> std::string {
                    size_t k = obj.find("\"" + key + "\"");
                    if (k == std::string::npos) return "";
                    size_t start = obj.find('"', k + key.size() + 1);
                    if (start == std::string::npos) return "";
                    size_t end = obj.find('"', start + 1);
                    return obj.substr(start + 1, end - start - 1);
                };

                std::string backup = extract_str("backup");
                std::string path = extract_str("path");
                std::string uid = extract_str("uid");
                std::string gid = extract_str("gid");
                std::string mode = extract_str("mode");

                if (!backup.empty()) {
                    std::string backup_path = directory / (name + "-backup-" + std::to_string(idx) + ".py");
                    std::string cp_backup_cmd = "docker cp " + name + ":" + backup + " \"" + backup_path.string() + "\"";
                    std::system(cp_backup_cmd.c_str());
                }

                // Check if path is mounted (naive check)
                bool mounted = false;
                size_t mounts_pos = info_json.find("\"Mounts\"");
                if (mounts_pos != std::string::npos) {
                    size_t mounts_end = info_json.find("]", mounts_pos);
                    std::string mounts_section = info_json.substr(mounts_pos, mounts_end - mounts_pos);
                    if (mounts_section.find("\"Destination\":\"" + path + "\"") != std::string::npos ||
                        mounts_section.find("\"Destination\":\"" + path.substr(0, path.find_last_of('/')) + "\"") != std::string::npos) {
                        mounted = true;
                    }
                }

                if (!mounted) {
                    std::string local_name = "model-" + std::to_string(idx) + ".py";
                    std::string cp_model_cmd = "docker cp " + name + ":" + path + " \"" + (build_dir / local_name).string() + "\"";
                    std::system(cp_model_cmd.c_str());

                    std::string copy_paths = "[\"" + local_name + "\",\"" + path + "\"]";
                    std::string copy_line = "COPY --chown=" + uid + ":" + gid + " --chmod=" + mode + " " + copy_paths;
                    dockerfile_lines.push_back(copy_line);
                }

                idx++;
            }

            if (dockerfile_lines.size() > 1) {
                std::string image_tag = "local/" + name + ":model-chains-" + expected.substr(0, 12);
                fs::path dockerfile_path = build_dir / "Dockerfile";
                std::ofstream dockerfile(dockerfile_path);
                if (!dockerfile) {
                    throw std::runtime_error("Cannot write Dockerfile: " + dockerfile_path.string());
                }
                for (const auto& line : dockerfile_lines) {
                    dockerfile << line << "\n";
                }
                dockerfile.close();

                std::string build_cmd = "docker build --pull=false --tag " + image_tag + " \"" + build_dir.string() + "\"";
                std::system(build_cmd.c_str());
                std::cout << "Image for future recreation: " << image_tag << std::endl;
                std::cout << "Use this image in the existing Compose/start configuration; current volume contents and container files are already updated." << std::endl;
            }

            // Recheck before restart
            std::string idle_cmd = "docker exec --user 0 " + name + " " + python + " /tmp/update-model-chains.py --idle";
            int idle_ret = std::system(idle_cmd.c_str());
            if (idle_ret == 0) {
                std::string restart_cmd = "docker restart --timeout 30 " + name;
                std::system(restart_cmd.c_str());
            } else if (idle_ret == 3) {
                std::cout << name << " has active work; it will load the updated Python modules on its next worker/manager process. No restart performed." << std::endl;
            } else {
                throw std::runtime_error("Could not recheck " + name + " before restart.");
            }

            std::string final_cmd = "docker exec --user 0 " + name + " " + python + " /tmp/update-model-chains.py";
            std::system(final_cmd.c_str());
        }

        // Third pass: smoke tests
        for (const auto& name : targets) {
            const auto& python = containers[name]["python"];
            std::string smoke_cmd = "docker exec --user 0 " + name + " " + python + " /tmp/update-model-chains.py --smoke";
            std::system(smoke_cmd.c_str());
        }

        std::cout << "Reports: " << directory.string() << std::endl;
        std::cout << "No model weights were removed. The Windows Companion app was not modified." << std::endl;

    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }

    return 0;
}
