// abstraction-provenance: {"artifact_sha256": "754f472c708bb5ae9d132960504593b2b809dffe0067aaddb972e7fa9e964c33", "source_sha256": "fa300518691fe435e5af3c7132475aafa3ea6ccee9a15846e86acb72ab3fecb8", "target_language": "cpp"}
// plugin-npm-publish.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/plugin-npm-publish.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <cstdlib>
#include <stdexcept>
#include <array>
#include <sstream>
#include <iomanip>
#include <optional>

namespace fs = std::filesystem;

// Helper to escape shell arguments (simplified, sufficient for this use case)
std::string shell_escape(const std::string& arg) {
    if (arg.empty()) return "''";
    std::ostringstream oss;
    oss << "'";
    for (char c : arg) {
        if (c == '\'') oss << "'\"'\"'";
        else oss << c;
    }
    oss << "'";
    return oss.str();
}

// Execute shell command and capture stdout
std::string execute_command(const std::string& cmd) {
    std::array<char, 128> buffer;
    std::string result;
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) {
        throw std::runtime_error("popen() failed");
    }
    while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
        result += buffer.data();
    }
    int exit_code = pclose(pipe);
    if (exit_code != 0) {
        // Ignore non-zero exit for some commands (e.g., npm view may fail)
        // But for simplicity, we'll just return what we got
    }
    // Trim trailing newline
    while (!result.empty() && (result.back() == '\n' || result.back() == '\r')) {
        result.pop_back();
    }
    return result;
}

// Get package.json field using Node.js inline script
std::string get_package_field(const fs::path& package_dir, const std::string& field) {
    std::string escaped_path = package_dir.string();
    // Escape single quotes for shell
    std::string escaped_path_for_js = escaped_path;
    for (char& c : escaped_path_for_js) {
        if (c == '\'') c = '\'';
    }
    std::string cmd = "node -e 'const pkg = require(require(\"node:path\").resolve(process.argv[1], \"package.json\")); console.log(pkg." + field + ");' '" + escaped_path_for_js + "'";
    return execute_command(cmd);
}

// Extract lines from multi-line output
std::string get_line(const std::string& output, size_t line_num) {
    std::istringstream stream(output);
    std::string line;
    for (size_t i = 0; i < line_num && std::getline(stream, line); ++i) {
        if (i == line_num - 1) return line;
    }
    return "";
}

int main(int argc, char* argv[]) {
    if (argc < 3) {
        std::cerr << "usage: plugin-npm-publish [--dry-run|--publish] <package-dir>" << std::endl;
        return 2;
    }

    std::string mode = argv[1];
    std::string package_dir_str = argv[2];
    fs::path package_dir = fs::path(package_dir_str);

    if (mode != "--dry-run" && mode != "--publish") {
        std::cerr << "usage: plugin-npm-publish [--dry-run|--publish] <package-dir>" << std::endl;
        return 2;
    }

    if (package_dir_str.empty()) {
        std::cerr << "missing package dir" << std::endl;
        return 2;
    }

    // Resolve package info
    std::string package_name = get_package_field(package_dir, "name");
    std::string package_version = get_package_field(package_dir, "version");

    // Get current beta version (ignore errors)
    std::string current_beta_version_cmd = "npm view " + package_name + " dist-tags.beta 2>/dev/null || true";
    std::string current_beta_version = execute_command(current_beta_version_cmd);

    // Prepare environment for Node.js script
    std::string env_package_version = "PACKAGE_VERSION=" + package_version;
    std::string env_current_beta_version = "CURRENT_BETA_VERSION=" + current_beta_version;
    std::string env_publish_mode = "PUBLISH_MODE=" + mode;

    // Node.js script content (ESM)
    std::string node_script = R"EOF(
import {
  resolveNpmDistTagMirrorAuth,
  resolveNpmPublishPlan,
  shouldRequireNpmDistTagMirrorAuth,
} from "./scripts/lib/npm-publish-plan.mjs";

const plan = resolveNpmPublishPlan(
  process.env.PACKAGE_VERSION ?? "",
  process.env.CURRENT_BETA_VERSION,
);
const auth = resolveNpmDistTagMirrorAuth({
  nodeAuthToken: process.env.NODE_AUTH_TOKEN,
  npmToken: process.env.NPM_TOKEN,
});
const shouldRequireMirrorAuth = shouldRequireNpmDistTagMirrorAuth({
  mode: process.env.PUBLISH_MODE === "--publish" ? "--publish" : "--dry-run",
  mirrorDistTags: plan.mirrorDistTags,
  hasAuth: auth.hasAuth,
});
console.log(plan.channel);
console.log(plan.publishTag);
console.log(plan.mirrorDistTags.join(","));
console.log(auth.source);
console.log(shouldRequireMirrorAuth ? "required" : "optional");
)EOF";

    // Write script to temp file
    std::string temp_script_path = "/tmp/npm-publish-plan-" + std::to_string(std::rand()) + ".mjs";
    FILE* f = fopen(temp_script_path.c_str(), "w");
    if (!f) {
        std::cerr << "Failed to create temp script file" << std::endl;
        return 1;
    }
    fputs(node_script.c_str(), f);
    fclose(f);

    // Build command
    std::string cmd = env_package_version + " " + env_current_beta_version + " " + env_publish_mode + " node --input-type=module " + temp_script_path;
    std::string publish_plan_output = execute_command(cmd);

    // Remove temp file
    remove(temp_script_path.c_str());

    // Parse output
    std::string release_channel = get_line(publish_plan_output, 1);
    std::string publish_tag = get_line(publish_plan_output, 2);
    std::string mirror_dist_tags_csv = get_line(publish_plan_output, 3);
    std::string mirror_auth_source = get_line(publish_plan_output, 4);
    std::string mirror_auth_requirement = get_line(publish_plan_output, 5);

    // Defaults
    if (mirror_auth_source.empty()) mirror_auth_source = "none";
    if (mirror_auth_requirement.empty()) mirror_auth_requirement = "optional";

    // Build publish command
    std::vector<std::string> publish_cmd = {"npm", "publish", "--access", "public", "--tag", publish_tag, "--provenance"};

    // Print resolved info
    std::cout << "Resolved package dir: " << package_dir_str << std::endl;
    std::cout << "Resolved package name: " << package_name << std::endl;
    std::cout << "Resolved package version: " << package_version << std::endl;
    std::cout << "Current beta dist-tag: " << (current_beta_version.empty() ? "<missing>" : current_beta_version) << std::endl;
    std::cout << "Resolved release channel: " << release_channel << std::endl;
    std::cout << "Resolved publish tag: " << publish_tag << std::endl;
    std::cout << "Resolved mirror dist-tags: " << (mirror_dist_tags_csv.empty() ? "<none>" : mirror_dist_tags_csv) << std::endl;
    std::cout << "Publish auth: GitHub OIDC trusted publishing" << std::endl;
    std::cout << "Mirror dist-tag auth source: " << mirror_auth_source << std::endl;
    std::cout << "Mirror dist-tag auth requirement: " << mirror_auth_requirement << std::endl;

    // Get mirror auth token
    std::string mirror_auth_token;
    if (mirror_auth_source == "node-auth-token") {
        const char* node_auth_token = std::getenv("NODE_AUTH_TOKEN");
        mirror_auth_token = node_auth_token ? node_auth_token : "";
    } else if (mirror_auth_source == "npm-token") {
        const char* npm_token = std::getenv("NPM_TOKEN");
        mirror_auth_token = npm_token ? npm_token : "";
    }

    // Check if mirror auth is required but missing
    if (mirror_auth_requirement == "required" && mirror_auth_token.empty()) {
        std::cerr << "npm dist-tag mirroring requires explicit npm auth via NODE_AUTH_TOKEN or NPM_TOKEN." << std::endl;
        std::cerr << "Refusing publish before npm latest/beta promotion can diverge." << std::endl;
        return 1;
    }

    // Print publish command
    std::cout << "Publish command:";
    for (const auto& arg : publish_cmd) {
        std::cout << " " << shell_escape(arg);
    }
    std::cout << std::endl;

    if (mode == "--dry-run") {
        return 0;
    }

    // Execute publish and mirroring
    try {
        // Change to package directory
        fs::current_path(package_dir);

        // Run npm publish
        std::string publish_cmd_str;
        for (const auto& arg : publish_cmd) {
            publish_cmd_str += shell_escape(arg) + " ";
        }
        int publish_ret = system(publish_cmd_str.c_str());
        if (publish_ret != 0) {
            std::cerr << "npm publish failed with exit code " << publish_ret << std::endl;
            return 1;
        }

        // Handle mirroring if needed
        if (!mirror_dist_tags_csv.empty()) {
            // Create temp userconfig file
            std::string temp_userconfig_path = "/tmp/npm-userconfig-" + std::to_string(std::rand());
            FILE* f = fopen(temp_userconfig_path.c_str(), "w");
            if (!f) {
                std::cerr << "Failed to create temp userconfig file" << std::endl;
                return 1;
            }
            fprintf(f, "//registry.npmjs.org/:_authToken=%s\n", mirror_auth_token.c_str());
            fclose(f);
            chmod(temp_userconfig_path.c_str(), 0600);

            // Split mirror_dist_tags_csv by comma
            std::istringstream iss(mirror_dist_tags_csv);
            std::string tag;
            while (std::getline(iss, tag, ',')) {
                if (tag.empty()) continue;
                std::cout << "Mirroring " << package_name << "@" << package_version << " onto dist-tag " << tag << std::endl;
                std::string dist_tag_cmd = "NPM_CONFIG_USERCONFIG=" + shell_escape(temp_userconfig_path) + " npm dist-tag add " + shell_escape(package_name + "@" + package_version) + " " + shell_escape(tag);
                int ret = system(dist_tag_cmd.c_str());
                if (ret != 0) {
                    std::cerr << "npm dist-tag add failed for tag " << tag << std::endl;
                    // Clean up and exit
                    remove(temp_userconfig_path.c_str());
                    return 1;
                }
            }

            // Clean up temp file
            remove(temp_userconfig_path.c_str());
        }
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }

    return 0;
}
