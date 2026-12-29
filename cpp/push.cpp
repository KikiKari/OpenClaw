// abstraction-provenance: {"artifact_sha256": "530cb88876c750fd3eabcfd25adcceb81e75fb561c4b1bbcb74bd3e7aa48b13c", "source_sha256": "fde26dcd603ac650a610d1fcacab8e1a0e329f4dc886be42c70dd72d735ee30e", "target_language": "cpp"}
// push.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/pr-lib/push.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <array>
#include <cerrno>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <optional>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

struct CommandResult {
    int status = -1;
    std::string output;
};

static CommandResult run_command(const std::vector<std::string>& args,
                                 const std::optional<std::string>& input = std::nullopt) {
    int output_pipe[2];
    if (pipe(output_pipe) != 0) {
        return {-1, {}};
    }

    int input_pipe[2] = {-1, -1};
    if (input && pipe(input_pipe) != 0) {
        close(output_pipe[0]);
        close(output_pipe[1]);
        return {-1, {}};
    }

    pid_t pid = fork();
    if (pid < 0) {
        close(output_pipe[0]);
        close(output_pipe[1]);
        if (input) {
            close(input_pipe[0]);
            close(input_pipe[1]);
        }
        return {-1, {}};
    }

    if (pid == 0) {
        dup2(output_pipe[1], STDOUT_FILENO);
        dup2(output_pipe[1], STDERR_FILENO);
        if (input) {
            dup2(input_pipe[0], STDIN_FILENO);
        }
        close(output_pipe[0]);
        close(output_pipe[1]);
        if (input) {
            close(input_pipe[0]);
            close(input_pipe[1]);
        }

        std::vector<char*> argv;
        argv.reserve(args.size() + 1);
        for (const auto& arg : args) {
            argv.push_back(const_cast<char*>(arg.c_str()));
        }
        argv.push_back(nullptr);
        execvp(argv[0], argv.data());
        _exit(127);
    }

    close(output_pipe[1]);
    if (input) {
        close(input_pipe[0]);
        const char* data = input->data();
        size_t left = input->size();
        while (left > 0) {
            ssize_t written = write(input_pipe[1], data, left);
            if (written < 0) {
                if (errno == EINTR) continue;
                break;
            }
            data += written;
            left -= static_cast<size_t>(written);
        }
        close(input_pipe[1]);
    }

    std::string output;
    std::array<char, 8192> buffer{};
    for (;;) {
        ssize_t count = read(output_pipe[0], buffer.data(), buffer.size());
        if (count > 0) {
            output.append(buffer.data(), static_cast<size_t>(count));
        } else if (count == 0) {
            break;
        } else if (errno != EINTR) {
            break;
        }
    }
    close(output_pipe[0]);

    int wait_status = 0;
    while (waitpid(pid, &wait_status, 0) < 0 && errno == EINTR) {}
    int status = WIFEXITED(wait_status) ? WEXITSTATUS(wait_status)
                                       : (WIFSIGNALED(wait_status) ? 128 + WTERMSIG(wait_status) : -1);
    return {status, std::move(output)};
}

static std::string trim_trailing_newlines(std::string value) {
    while (!value.empty() && (value.back() == '\n' || value.back() == '\r')) {
        value.pop_back();
    }
    return value;
}

static std::string base64_encode(const std::string& input) {
    static constexpr char alphabet[] =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string output;
    output.reserve(((input.size() + 2) / 3) * 4);
    for (size_t i = 0; i < input.size(); i += 3) {
        unsigned int a = static_cast<unsigned char>(input[i]);
        unsigned int b = i + 1 < input.size() ? static_cast<unsigned char>(input[i + 1]) : 0;
        unsigned int c = i + 2 < input.size() ? static_cast<unsigned char>(input[i + 2]) : 0;
        unsigned int triple = (a << 16) | (b << 8) | c;
        output.push_back(alphabet[(triple >> 18) & 0x3f]);
        output.push_back(alphabet[(triple >> 12) & 0x3f]);
        output.push_back(i + 1 < input.size() ? alphabet[(triple >> 6) & 0x3f] : '=');
        output.push_back(i + 2 < input.size() ? alphabet[triple & 0x3f] : '=');
    }
    return output;
}

static std::string json_quote(const std::string& value) {
    std::string result = "\"";
    for (unsigned char c : value) {
        switch (c) {
            case '"': result += "\\\""; break;
            case '\\': result += "\\\\"; break;
            case '\b': result += "\\b"; break;
            case '\f': result += "\\f"; break;
            case '\n': result += "\\n"; break;
            case '\r': result += "\\r"; break;
            case '\t': result += "\\t"; break;
            default:
                if (c < 0x20) {
                    char escaped[7];
                    std::snprintf(escaped, sizeof(escaped), "\\u%04x", c);
                    result += escaped;
                } else {
                    result.push_back(static_cast<char>(c));
                }
        }
    }
    result.push_back('"');
    return result;
}

static std::string bash_percent_q(const std::string& value) {
    if (value.empty()) return "''";
    const auto safe = [](unsigned char c) {
        return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
               (c >= '0' && c <= '9') || c == '_' || c == '@' || c == '%' ||
               c == '+' || c == '=' || c == ':' || c == ',' || c == '.' ||
               c == '/' || c == '-';
    };
    if (std::all_of(value.begin(), value.end(), [&](unsigned char c) { return safe(c); })) {
        return value;
    }

    std::string result = "$'";
    for (unsigned char c : value) {
        switch (c) {
            case '\\': result += "\\\\"; break;
            case '\'': result += "\\'"; break;
            case '\n': result += "\\n"; break;
            case '\r': result += "\\r"; break;
            case '\t': result += "\\t"; break;
            default:
                if (c < 0x20 || c >= 0x7f) {
                    char escaped[5];
                    std::snprintf(escaped, sizeof(escaped), "\\x%02x", c);
                    result += escaped;
                } else {
                    result.push_back(static_cast<char>(c));
                }
        }
    }
    result.push_back('\'');
    return result;
}

static std::string pr_head_owner;
static std::string pr_head_repo_name;
static std::string pr_head_repo_url;

static void load_pr_metadata() {
    const std::string script =
        "source .local/pr-meta.env >/dev/null 2>&1; "
        "printf '%s\\0%s\\0%s\\0' \"${PR_HEAD_OWNER-}\" "
        "\"${PR_HEAD_REPO_NAME-}\" \"${PR_HEAD_REPO_URL-}\"";
    CommandResult result = run_command({"bash", "-c", script});
    size_t start = 0;
    std::array<std::string*, 3> destinations{
        &pr_head_owner, &pr_head_repo_name, &pr_head_repo_url
    };
    for (auto* destination : destinations) {
        size_t end = result.output.find('\0', start);
        if (end == std::string::npos) {
            *destination = {};
            return;
        }
        *destination = result.output.substr(start, end - start);
        start = end + 1;
    }
}

std::optional<std::string> resolve_head_push_url() {
    load_pr_metadata();

    if (!pr_head_owner.empty() && !pr_head_repo_name.empty()) {
        return "https://github.com/" + pr_head_owner + "/" + pr_head_repo_name + ".git";
    }

    if (!pr_head_repo_url.empty() && pr_head_repo_url != "null") {
        if (pr_head_repo_url.size() >= 4 &&
            pr_head_repo_url.compare(pr_head_repo_url.size() - 4, 4, ".git") == 0) {
            return pr_head_repo_url;
        }
        return pr_head_repo_url + ".git";
    }

    return std::nullopt;
}

std::optional<std::string> resolve_head_push_url_https() {
    return resolve_head_push_url();
}

static std::vector<std::string> split_lines(const std::string& text) {
    std::vector<std::string> lines;
    std::istringstream stream(text);
    std::string line;
    while (std::getline(stream, line)) {
        if (!line.empty() && line.back() == '\r') line.pop_back();
        lines.push_back(line);
    }
    return lines;
}

static std::string git_blob_contents(const std::string& oid, bool& ok) {
    CommandResult result = run_command({"git", "cat-file", "-p", oid});
    ok = result.status == 0;
    return result.output;
}

static std::string extract_field(const std::string& text, size_t field_index) {
    std::istringstream stream(text);
    std::string field;
    for (size_t i = 0; i <= field_index; ++i) {
        if (!(stream >> field)) return {};
    }
    return field;
}

static void fatal(const std::string& message) {
    std::cerr << message << '\n';
    std::exit(1);
}

std::optional<std::string> graphql_push_to_fork(const std::string& repo_nwo,
                                                const std::string& branch,
                                                const std::string& expected_oid) {
    constexpr long long max_blob_bytes = 5LL * 1024 * 1024;
    std::vector<std::string> additions;
    std::vector<std::string> deletions;

    CommandResult added = run_command({
        "git", "diff", "--no-renames", "--name-only", "--diff-filter=AM",
        expected_oid, "HEAD"
    });
    if (added.status != 0) {
        std::cerr << added.output;
        return std::nullopt;
    }

    for (const std::string& fpath : split_lines(added.output)) {
        if (fpath.empty()) continue;

        CommandResult tree = run_command({"git", "ls-tree", "HEAD", "--", fpath});
        if (tree.status != 0 || trim_trailing_newlines(tree.output).empty()) {
            std::cerr << "GraphQL push could not resolve path in HEAD tree: " << fpath << '\n';
            return std::nullopt;
        }

        const std::string entry = trim_trailing_newlines(tree.output);
        const std::string file_mode = extract_field(entry, 0);
        const std::string file_type = extract_field(entry, 1);
        const std::string file_oid = extract_field(entry, 2);

        if (file_type != "blob" || file_mode == "160000") {
            std::cerr << "GraphQL push only supports blob files; refusing " << fpath
                      << " (mode=" << file_mode << " type=" << file_type << ")\n";
            return std::nullopt;
        }

        CommandResult size_result = run_command({"git", "cat-file", "-s", file_oid});
        if (size_result.status != 0) {
            std::cerr << size_result.output;
            return std::nullopt;
        }
        long long blob_size = 0;
        try {
            blob_size = std::stoll(trim_trailing_newlines(size_result.output));
        } catch (...) {
            std::cerr << "Unable to determine blob size for " << fpath << '\n';
            return std::nullopt;
        }

        if (blob_size > max_blob_bytes) {
            std::cerr << "GraphQL push refused large file " << fpath << " (" << blob_size
                      << " bytes > " << max_blob_bytes << ")\n";
            return std::nullopt;
        }

        bool blob_ok = false;
        std::string contents = git_blob_contents(file_oid, blob_ok);
        if (!blob_ok) {
            std::cerr << "Unable to read git blob for " << fpath << '\n';
            return std::nullopt;
        }

        additions.push_back("{\"path\":" + json_quote(fpath) +
                            ",\"contents\":" + json_quote(base64_encode(contents)) + "}");
    }

    CommandResult deleted = run_command({
        "git", "diff", "--no-renames", "--name-only", "--diff-filter=D",
        expected_oid, "HEAD"
    });
    if (deleted.status != 0) {
        std::cerr << deleted.output;
        return std::nullopt;
    }

    for (const std::string& fpath : split_lines(deleted.output)) {
        if (!fpath.empty()) {
            deletions.push_back("{\"path\":" + json_quote(fpath) + "}");
        }
    }

    CommandResult headline_result = run_command({"git", "log", "-1", "--format=%s", "HEAD"});
    if (headline_result.status != 0) {
        std::cerr << headline_result.output;
        return std::nullopt;
    }
    const std::string headline = trim_trailing_newlines(headline_result.output);

    std::string additions_json = "[";
    for (size_t i = 0; i < additions.size(); ++i) {
        if (i) additions_json += ",";
        additions_json += additions[i];
    }
    additions_json += "]";

    std::string deletions_json = "[";
    for (size_t i = 0; i < deletions.size(); ++i) {
        if (i) deletions_json += ",";
        deletions_json += deletions[i];
    }
    deletions_json += "]";

    const std::string query =
        "mutation($input: CreateCommitOnBranchInput!) {\n"
        "  createCommitOnBranch(input: $input) {\n"
        "    commit { oid url }\n"
        "  }\n"
        "}";

    const std::string variables =
        "{\"input\":{\"branch\":{\"repositoryNameWithOwner\":" + json_quote(repo_nwo) +
        ",\"branchName\":" + json_quote(branch) +
        "},\"message\":{\"headline\":" + json_quote(headline) +
        "},\"fileChanges\":{\"additions\":" + additions_json +
        ",\"deletions\":" + deletions_json +
        "},\"expectedHeadOid\":" + json_quote(expected_oid) + "}}";

    CommandResult result = run_command(
        {"gh", "api", "graphql", "-f", "query=" + query, "--input", "-"}, variables + "\n");
    if (result.status != 0) {
        std::cerr << "GraphQL push failed: " << result.output;
        return std::nullopt;
    }

    CommandResult oid_result = run_command(
        {"jq", "-r", ".data.createCommitOnBranch.commit.oid // empty"}, result.output);
    const std::string new_oid = trim_trailing_newlines(oid_result.output);
    if (oid_result.status != 0 || new_oid.empty()) {
        std::cerr << "GraphQL push returned no commit OID: " << result.output;
        return std::nullopt;
    }

    std::cerr << "GraphQL push succeeded: " << new_oid << '\n';
    return new_oid;
}

void verify_pr_head_branch_matches_expected(const std::string& pr,
                                            const std::string& expected_head) {
    CommandResult result = run_command({
        "gh", "pr", "view", pr, "--json", "headRefName", "--jq", ".headRefName"
    });
    const std::string current_head = trim_trailing_newlines(result.output);
    if (result.status != 0 || current_head != expected_head) {
        std::cout << "PR head branch changed from " << expected_head << " to "
                  << current_head << ". Re-run prepare-init.\n";
        std::exit(1);
    }
}

void setup_prhead_remote() {
    auto push_url = resolve_head_push_url();
    if (!push_url) {
        fatal("Unable to resolve PR head repo push URL.");
    }

    run_command({"git", "remote", "remove", "prhead"});
    CommandResult added = run_command({"git", "remote", "add", "prhead", *push_url});
    if (added.status != 0) {
        std::cerr << added.output;
        std::exit(1);
    }
}

static std::string remote_branch_sha(const std::string& pr_head) {
    CommandResult result = run_command(
        {"git", "ls-remote", "prhead", "refs/heads/" + pr_head});
    if (result.status != 0) return {};
    return extract_field(result.output, 0);
}

std::string resolve_prhead_remote_sha(const std::string& pr_head) {
    std::string remote_sha = remote_branch_sha(pr_head);
    if (remote_sha.empty()) {
        auto https_url = resolve_head_push_url_https();
        CommandResult current_result = run_command({"git", "remote", "get-url", "prhead"});
        std::string current_push_url = current_result.status == 0
                                           ? trim_trailing_newlines(current_result.output)
                                           : std::string();

        if (https_url && !https_url->empty() && *https_url != current_push_url) {
            std::cerr << "SSH remote failed; falling back to HTTPS...\n";
            CommandResult set_url = run_command({"git", "remote", "set-url", "prhead", *https_url});
            if (set_url.status != 0) {
                std::cerr << set_url.output;
            }
            CommandResult set_push_url = run_command(
                {"git", "remote", "set-url", "--push", "prhead", *https_url});
            if (set_push_url.status != 0) {
                std::cerr << set_push_url.output;
            }
            remote_sha = remote_branch_sha(pr_head);
        }

        if (remote_sha.empty()) {
            fatal("Remote branch refs/heads/" + pr_head + " not found on prhead");
        }
    }
    return remote_sha;
}

static std::string gh_pr_head_oid(const std::string& pr) {
    CommandResult result = run_command({
        "gh", "pr", "view", pr, "--json", "headRefOid", "--jq", ".headRefOid"
    });
    if (result.status != 0) {
        std::cerr << result.output;
        std::exit(1);
    }
    return trim_trailing_newlines(result.output);
}

bool wait_for_pr_head_sha(const std::string& pr, const std::string& expected_sha,
                          int attempts, int interval_seconds) {
    for (int attempt = 0; attempt < attempts; ++attempt) {
        if (gh_pr_head_oid(pr) == expected_sha) return true;
        if (attempt + 1 < attempts) {
            std::this_thread::sleep_for(std::chrono::seconds(interval_seconds));
        }
    }
    return false;
}

bool run_prepare_push_retry_gates(const std::string& docs_only) {
    CommandResult result = run_command({"run_prepare_push_retry_gates", docs_only});
    if (result.status != 0) {
        std::cerr << result.output;
        return false;
    }
    return true;
}

void push_prep_head_to_pr_branch(const std::string& pr,
                                 const std::string& pr_head,
                                 std::string prep_head_sha,
                                 std::string lease_sha,
                                 const std::string& rerun_gates_on_lease_retry = "false",
                                 const std::string& docs_only = "false",
                                 const std::string& result_env_path = ".local/push-result.env") {
    setup_prhead_remote();

    std::string remote_sha = resolve_prhead_remote_sha(pr_head);
    std::string pushed_from_sha = remote_sha;

    if (remote_sha == prep_head_sha) {
        std::cout << "Remote branch already at local prep HEAD; skipping push.\n";
    } else {
        if (remote_sha != lease_sha) {
            std::cout << "Remote SHA " << remote_sha << " differs from PR head SHA "
                      << lease_sha << ". Refreshing lease SHA from remote.\n";
            lease_sha = remote_sha;
        }
        pushed_from_sha = lease_sha;

        CommandResult push_output = run_command({
            "git", "push", "--force-with-lease=refs/heads/" + pr_head + ":" + lease_sha,
            "prhead", "HEAD:" + pr_head
        });

        if (push_output.status != 0) {
            std::cout << "Push failed: " << push_output.output;

            std::string lower_output = push_output.output;
            std::transform(lower_output.begin(), lower_output.end(), lower_output.begin(),
                           [](unsigned char c) { return static_cast<char>(std::tolower(c)); });

            const bool permission_error =
                lower_output.find("permission") != std::string::npos ||
                lower_output.find("denied") != std::string::npos ||
                lower_output.find("403") != std::string::npos ||
                lower_output.find("forbidden") != std::string::npos;

            if (permission_error) {
                std::cout << "Permission denied on git push; trying GraphQL createCommitOnBranch fallback...\n";
                load_pr_metadata();
                if (!pr_head_owner.empty() && !pr_head_repo_name.empty()) {
                    auto graphql_oid = graphql_push_to_fork(
                        pr_head_owner + "/" + pr_head_repo_name, pr_head, lease_sha);
                    if (!graphql_oid) std::exit(1);
                    prep_head_sha = *graphql_oid;
                } else {
                    fatal("Git push permission denied and no fork owner/repo info for GraphQL fallback.");
                }
            } else {
                std::cout << "Lease push failed, retrying once with fresh PR head...\n";
                lease_sha = gh_pr_head_oid(pr);
                pushed_from_sha = lease_sha;

                if (rerun_gates_on_lease_retry == "true") {
                    CommandResult fetch = run_command({
                        "git", "fetch", "origin", "pull/" + pr + "/head:pr-" + pr + "-latest",
                        "--force"
                    });
                    if (fetch.status != 0) {
                        std::cerr << fetch.output;
                        std::exit(1);
                    }

                    CommandResult rebase = run_command({"git", "rebase", "pr-" + pr + "-latest"});
                    if (rebase.status != 0) {
                        std::cerr << rebase.output;
                        std::exit(1);
                    }

                    CommandResult head = run_command({"git", "rev-parse", "HEAD"});
                    if (head.status != 0) {
                        std::cerr << head.output;
                        std::exit(1);
                    }
                    prep_head_sha = trim_trailing_newlines(head.output);

                    if (!run_prepare_push_retry_gates(docs_only)) {
                        std::exit(1);
                    }
                }

                push_output = run_command({
                    "git", "push", "--force-with-lease=refs/heads/" + pr_head + ":" + lease_sha,
                    "prhead", "HEAD:" + pr_head
                });

                if (push_output.status != 0) {
                    std::cout << "Retry push failed: " << push_output.output;
                    load_pr_metadata();
                    if (!pr_head_owner.empty() && !pr_head_repo_name.empty()) {
                        std::cout << "Retry failed; trying GraphQL createCommitOnBranch fallback...\n";
                        auto graphql_oid = graphql_push_to_fork(
                            pr_head_owner + "/" + pr_head_repo_name, pr_head, lease_sha);
                        if (!graphql_oid) std::exit(1);
                        prep_head_sha = *graphql_oid;
                    } else {
                        fatal("Git push failed and no fork owner/repo info for GraphQL fallback.");
                    }
                }
            }
        }
    }

    if (!wait_for_pr_head_sha(pr, prep_head_sha, 8, 3)) {
        const std::string observed_sha = gh_pr_head_oid(pr);
        fatal("Pushed head SHA propagation timed out. expected=" + prep_head_sha +
              " observed=" + observed_sha);
    }

    const std::string pr_head_sha_after = gh_pr_head_oid(pr);

    CommandResult fetch_main = run_command({"git", "fetch", "origin", "main"});
    if (fetch_main.status != 0) {
        std::cerr << fetch_main.output;
        std::exit(1);
    }

    CommandResult fetch_verify = run_command({
        "git", "fetch", "origin", "pull/" + pr + "/head:pr-" + pr + "-verify", "--force"
    });
    if (fetch_verify.status != 0) {
        std::cerr << fetch_verify.output;
        std::exit(1);
    }

    CommandResult ancestor = run_command({
        "git", "merge-base", "--is-ancestor", "origin/main", "pr-" + pr + "-verify"
    });
    if (ancestor.status != 0) {
        fatal("PR branch is behind main after push.");
    }

    run_command({"git", "branch", "-D", "pr-" + pr + "-verify"});

    std::ofstream result_file(result_env_path, std::ios::out | std::ios::trunc);
    if (!result_file) {
        fatal("Unable to write push result file: " + result_env_path);
    }
    result_file << "PUSH_PREP_HEAD_SHA=" << bash_percent_q(prep_head_sha) << '\n'
                << "PUSHED_FROM_SHA=" << bash_percent_q(pushed_from_sha) << '\n'
                << "PR_HEAD_SHA_AFTER_PUSH=" << bash_percent_q(pr_head_sha_after) << '\n';
    if (!result_file) {
        fatal("Unable to write push result file: " + result_env_path);
    }
}
