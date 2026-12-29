// abstraction-provenance: {"artifact_sha256": "30a679bb90d23a50d94a13693c7def0fdadfba3585657bf1d13dba77a0d901bd", "source_sha256": "2831a8a242630f9e502bf810a5eba7959a0a033472a3dd6c333bc3178d2227d2", "target_language": "cpp"}
// gates.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/pr-lib/gates.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <vector>
#include <string>
#include <cstdlib>
#include <ctime>
#include <algorithm>
#include <filesystem>
#include <stdexcept>
#include <map>

namespace fs = std::filesystem;

// Helper function to execute shell commands and capture output
std::string execute_command(const std::string& cmd) {
    std::array<char, 128> buffer;
    std::string result;
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
        result += buffer.data();
    }
    pclose(pipe);
    // Remove trailing newline
    if (!result.empty() && result.back() == '\n') {
        result.pop_back();
    }
    return result;
}

// Helper to check if a file path is docs-only (placeholder implementation)
bool path_is_docsish(const std::string& path) {
    // Placeholder: assume docs if path starts with "docs/"
    return path.rfind("docs/", 0) == 0 || 
           path == "README.md" || 
           path == "CONTRIBUTING.md" ||
           path.rfind("changelog/", 0) == 0;
}

// Placeholder: check if file list is docs-only
bool file_list_is_docsish_only(const std::string& file_list) {
    std::istringstream iss(file_list);
    std::string line;
    while (std::getline(iss, line)) {
        if (!line.empty() && !path_is_docsish(line)) {
            return false;
        }
    }
    return true;
}

// Placeholder: check if changelog is required for changed files
bool changelog_required_for_changed_files(const std::string& changed_files) {
    // Placeholder: always require changelog unless only docs changed
    return !changed_files.empty() && !file_list_is_docsish_only(changed_files);
}

// Placeholder: normalize PR changelog entries
void normalize_pr_changelog_entries(const std::string& pr) {
    // Placeholder: no-op
}

// Placeholder: validate changelog merge hygiene
void validate_changelog_merge_hygiene() {
    // Placeholder: no-op
}

// Placeholder: validate changelog entry for PR
void validate_changelog_entry_for_pr(const std::string& pr, const std::string& author) {
    // Placeholder: no-op
}

// Placeholder: run_quiet_logged - runs a command and logs output
void run_quiet_logged(const std::string& description, const std::string& log_path, const std::string& cmd) {
    std::cout << "Running: " << description << std::endl;
    std::string output = execute_command(cmd);
    std::ofstream log(log_path);
    if (!log) {
        throw std::runtime_error("Failed to open log file: " + log_path);
    }
    log << output;
    log.close();
}

// Placeholder: bootstrap_deps_if_needed
void bootstrap_deps_if_needed() {
    // Placeholder: no-op
}

// Placeholder: enter_worktree
void enter_worktree(const std::string& pr, bool flag) {
    // Placeholder: no-op
}

// Placeholder: checkout_prep_branch
void checkout_prep_branch(const std::string& pr) {
    // Placeholder: no-op
}

// Placeholder: require_artifact
void require_artifact(const std::string& path) {
    if (!fs::exists(path)) {
        throw std::runtime_error("Artifact not found: " + path);
    }
}

// Helper to escape strings for shell-safe output (using %q equivalent)
std::string shell_escape(const std::string& s) {
    std::string result = "'";
    for (char c : s) {
        if (c == '\'') {
            result += "'\"'\"'";
        } else {
            result += c;
        }
    }
    result += "'";
    return result;
}

int main(int argc, char* argv[]) {
    try {
        std::string pr = (argc > 1) ? argv[1] : "";
        if (pr.empty()) {
            std::cerr << "Usage: " << argv[0] << " <pr_number>" << std::endl;
            return 1;
        }

        enter_worktree(pr, false);
        checkout_prep_branch(pr);
        bootstrap_deps_if_needed();
        require_artifact(".local/pr-meta.env");

        // Source .local/pr-meta.env (simplified: assume it's a key=value file)
        std::map<std::string, std::string> env_vars;
        std::ifstream pr_meta(".local/pr-meta.env");
        if (pr_meta) {
            std::string line;
            while (std::getline(pr_meta, line)) {
                if (line.empty() || line[0] == '#') continue;
                size_t eq = line.find('=');
                if (eq != std::string::npos) {
                    std::string key = line.substr(0, eq);
                    std::string val = line.substr(eq + 1);
                    // Remove surrounding quotes if present
                    if (val.size() >= 2 && val.front() == '"' && val.back() == '"') {
                        val = val.substr(1, val.size() - 2);
                    }
                    env_vars[key] = val;
                }
            }
        }
        pr_meta.close();

        std::string changed_files_cmd = "git diff --name-only origin/main...HEAD";
        std::string changed_files = execute_command(changed_files_cmd);

        std::string non_docs;
        std::istringstream iss(changed_files);
        std::string line;
        while (std::getline(iss, line)) {
            if (line.empty()) continue;
            if (!path_is_docsish(line)) {
                if (!non_docs.empty()) non_docs += "\n";
                non_docs += line;
            }
        }

        bool docs_only = false;
        if (!changed_files.empty() && non_docs.empty()) {
            docs_only = true;
        }

        bool changelog_required = changelog_required_for_changed_files(changed_files);

        bool has_changelog_update = false;
        std::istringstream changed_files_stream(changed_files);
        while (std::getline(changed_files_stream, line)) {
            if (line == "CHANGELOG.md") {
                has_changelog_update = true;
                break;
            }
        }

        std::string unsupported_changelog_fragments_cmd = "printf '%s\\n' " + shell_escape(changed_files) + " | rg '^changelog/fragments/' || true";
        std::string unsupported_changelog_fragments = execute_command(unsupported_changelog_fragments_cmd);

        if (!unsupported_changelog_fragments.empty()) {
            std::cout << "Unsupported changelog fragment files detected:" << std::endl;
            std::cout << unsupported_changelog_fragments << std::endl;
            std::cout << "Move changelog fragment content into CHANGELOG.md and remove changelog/fragments files." << std::endl;
            return 1;
        }

        if (changelog_required && !has_changelog_update) {
            std::cout << "Missing changelog update. Add CHANGELOG.md changes." << std::endl;
            return 1;
        }

        if (has_changelog_update) {
            normalize_pr_changelog_entries(pr);
        }

        if (changelog_required) {
            std::string contrib = env_vars.count("PR_AUTHOR") ? env_vars["PR_AUTHOR"] : "";
            validate_changelog_merge_hygiene();
            validate_changelog_entry_for_pr(pr, contrib);
        } else {
            std::cout << "Changelog not required for this changed-file set." << std::endl;
        }

        std::string current_head_cmd = "git rev-parse HEAD";
        std::string current_head = execute_command(current_head_cmd);

        std::string previous_last_verified_head = "";
        std::string previous_full_gates_head = "";

        if (fs::exists(".local/gates.env")) {
            std::ifstream gates_env(".local/gates.env");
            if (gates_env) {
                std::string line;
                while (std::getline(gates_env, line)) {
                    if (line.empty() || line[0] == '#') continue;
                    size_t eq = line.find('=');
                    if (eq != std::string::npos) {
                        std::string key = line.substr(0, eq);
                        std::string val = line.substr(eq + 1);
                        if (key == "LAST_VERIFIED_HEAD_SHA") {
                            previous_last_verified_head = val;
                        } else if (key == "FULL_GATES_HEAD_SHA") {
                            previous_full_gates_head = val;
                        }
                    }
                }
            }
            gates_env.close();
        }

        std::string gates_mode = "full";
        bool reuse_gates = false;

        if (docs_only && !previous_last_verified_head.empty()) {
            std::string merge_base_cmd = "git merge-base --is-ancestor " + previous_last_verified_head + " HEAD 2>/dev/null";
            int merge_base_result = system(merge_base_cmd.c_str());
            if (merge_base_result == 0) {
                std::string delta_since_verified_cmd = "git diff --name-only " + previous_last_verified_head + "..HEAD";
                std::string delta_since_verified = execute_command(delta_since_verified_cmd);
                if (delta_since_verified.empty() || file_list_is_docsish_only(delta_since_verified)) {
                    reuse_gates = true;
                }
            }
        }

        if (reuse_gates) {
            gates_mode = "reused_docs_only";
            std::cout << "Docs/changelog-only delta since last verified head " << previous_last_verified_head << "; reusing prior gates." << std::endl;
        } else {
            run_quiet_logged("pnpm build", ".local/gates-build.log", "pnpm build");
            run_quiet_logged("pnpm check", ".local/gates-check.log", "pnpm check");

            if (docs_only) {
                gates_mode = "docs_only";
                std::cout << "Docs-only change detected with high confidence; skipping pnpm test." << std::endl;
            } else {
                gates_mode = "full";
                std::cout << "Running pnpm test with OPENCLAW_VITEST_MAX_WORKERS=4." << std::endl;
                run_quiet_logged("pnpm test", ".local/gates-test.log", "env OPENCLAW_VITEST_MAX_WORKERS=4 pnpm test");
                previous_full_gates_head = current_head;
            }
        }

        // Write gates.env
        std::ofstream gates_env(".local/gates.env");
        if (!gates_env) {
            throw std::runtime_error("Failed to open .local/gates.env for writing");
        }

        time_t now = time(nullptr);
        char time_buf[20];
        strftime(time_buf, sizeof(time_buf), "%Y-%m-%dT%H:%M:%SZ", gmtime(&now));

        gates_env << "PR_NUMBER=" << shell_escape(pr) << std::endl;
        gates_env << "DOCS_ONLY=" << (docs_only ? "true" : "false") << std::endl;
        gates_env << "CHANGELOG_REQUIRED=" << (changelog_required ? "true" : "false") << std::endl;
        gates_env << "GATES_MODE=" << gates_mode << std::endl;
        gates_env << "LAST_VERIFIED_HEAD_SHA=" << shell_escape(current_head) << std::endl;
        gates_env << "FULL_GATES_HEAD_SHA=" << shell_escape(previous_full_gates_head) << std::endl;
        gates_env << "GATES_PASSED_AT=" << shell_escape(std::string(time_buf)) << std::endl;
        gates_env.close();

        std::cout << "docs_only=" << (docs_only ? "true" : "false") << std::endl;
        std::cout << "changelog_required=" << (changelog_required ? "true" : "false") << std::endl;
        std::cout << "gates_mode=" << gates_mode << std::endl;
        std::cout << "wrote=.local/gates.env" << std::endl;

        return 0;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
}
