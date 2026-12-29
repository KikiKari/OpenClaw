// abstraction-provenance: {"artifact_sha256": "d1530cb19ecd6a21976388bb23bc6d740c60e26e3d4ca7a7c0ac0c5a6e299292", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "cpp"}
// git_source_inventory.py — portiert nach cpp
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/git_source_inventory.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <array>
#include <atomic>
#include <cerrno>
#include <chrono>
#include <cctype>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <memory>
#include <mutex>
#include <openssl/sha.h>
#include <signal.h>
#include <stdexcept>
#include <string>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <thread>
#include <tuple>
#include <unistd.h>
#include <vector>
#include <nlohmann/json.hpp>

using InventoryJson = nlohmann::ordered_json;

namespace git_source_inventory_detail {

inline std::string read_file(FILE* file) {
    if (std::fflush(file) != 0 || std::fseek(file, 0, SEEK_SET) != 0) {
        throw std::runtime_error("failed to read subprocess output");
    }

    std::string result;
    std::array<char, 65536> buffer{};
    for (;;) {
        const std::size_t count = std::fread(buffer.data(), 1, buffer.size(), file);
        result.append(buffer.data(), count);
        if (count < buffer.size()) {
            if (std::ferror(file)) {
                throw std::runtime_error("failed to read subprocess output");
            }
            break;
        }
    }
    return result;
}

inline std::string run_process(const std::vector<std::string>& arguments,
                               const std::string& input = std::string(),
                               int timeout_seconds = 1800) {
    if (arguments.empty()) {
        throw std::invalid_argument("empty subprocess command");
    }

    FILE* input_file = std::tmpfile();
    FILE* output_file = std::tmpfile();
    FILE* error_file = std::tmpfile();
    if (!input_file || !output_file || !error_file) {
        if (input_file) std::fclose(input_file);
        if (output_file) std::fclose(output_file);
        if (error_file) std::fclose(error_file);
        throw std::runtime_error("failed to create subprocess temporary files");
    }

    if (!input.empty() &&
        std::fwrite(input.data(), 1, input.size(), input_file) != input.size()) {
        std::fclose(input_file);
        std::fclose(output_file);
        std::fclose(error_file);
        throw std::runtime_error("failed to write subprocess input");
    }
    std::fflush(input_file);
    std::rewind(input_file);

    const pid_t pid = ::fork();
    if (pid < 0) {
        std::fclose(input_file);
        std::fclose(output_file);
        std::fclose(error_file);
        throw std::runtime_error("failed to start subprocess");
    }

    if (pid == 0) {
        ::dup2(::fileno(input_file), STDIN_FILENO);
        ::dup2(::fileno(output_file), STDOUT_FILENO);
        ::dup2(::fileno(error_file), STDERR_FILENO);
        ::close(::fileno(input_file));
        ::close(::fileno(output_file));
        ::close(::fileno(error_file));

        std::vector<char*> argv;
        argv.reserve(arguments.size() + 1);
        for (const auto& argument : arguments) {
            argv.push_back(const_cast<char*>(argument.c_str()));
        }
        argv.push_back(nullptr);
        ::execvp(argv[0], argv.data());
        _exit(127);
    }

    const auto deadline = std::chrono::steady_clock::now() +
                          std::chrono::seconds(timeout_seconds);
    int status = 0;
    bool finished = false;
    while (std::chrono::steady_clock::now() < deadline) {
        const pid_t result = ::waitpid(pid, &status, WNOHANG);
        if (result == pid) {
            finished = true;
            break;
        }
        if (result < 0 && errno != EINTR) {
            break;
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(10));
    }

    if (!finished) {
        ::kill(pid, SIGKILL);
        while (::waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
        std::fclose(input_file);
        std::fclose(output_file);
        std::fclose(error_file);
        throw std::runtime_error("subprocess timed out");
    }

    std::string output;
    std::string error;
    try {
        output = read_file(output_file);
        error = read_file(error_file);
    } catch (...) {
        std::fclose(input_file);
        std::fclose(output_file);
        std::fclose(error_file);
        throw;
    }

    std::fclose(input_file);
    std::fclose(output_file);
    std::fclose(error_file);

    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        throw std::runtime_error("subprocess failed: " + error);
    }
    return output;
}

inline std::string git(const std::filesystem::path& mirror,
                       const std::vector<std::string>& arguments,
                       const std::string& input = std::string()) {
    std::vector<std::string> command{"git", "-C", mirror.string()};
    command.insert(command.end(), arguments.begin(), arguments.end());
    return run_process(command, input);
}

inline std::vector<std::string> split(const std::string& value, char delimiter) {
    std::vector<std::string> result;
    std::size_t start = 0;
    for (;;) {
        const std::size_t position = value.find(delimiter, start);
        if (position == std::string::npos) {
            result.push_back(value.substr(start));
            break;
        }
        result.push_back(value.substr(start, position - start));
        start = position + 1;
    }
    return result;
}

inline std::vector<std::string> split_lines(const std::string& value) {
    std::vector<std::string> result;
    std::size_t start = 0;
    while (start < value.size()) {
        const std::size_t end = value.find('\n', start);
        const std::size_t limit = end == std::string::npos ? value.size() : end;
        if (limit > start) {
            std::size_t actual_limit = limit;
            if (value[actual_limit - 1] == '\r') --actual_limit;
            result.push_back(value.substr(start, actual_limit - start));
        }
        if (end == std::string::npos) break;
        start = end + 1;
    }
    return result;
}

inline std::vector<std::string> split_nul(const std::string& value) {
    return split(value, '\0');
}

template <typename Input, typename Function>
auto parallel_map(const std::vector<Input>& inputs, std::size_t max_workers, Function function)
    -> std::vector<decltype(function(inputs.front()))> {
    using Result = decltype(function(inputs.front()));
    std::vector<Result> results(inputs.size());
    if (inputs.empty()) return results;

    std::atomic<std::size_t> next{0};
    std::exception_ptr failure;
    std::mutex failure_mutex;
    const std::size_t worker_count = std::min(max_workers, inputs.size());
    std::vector<std::thread> workers;
    workers.reserve(worker_count);

    for (std::size_t worker = 0; worker < worker_count; ++worker) {
        workers.emplace_back([&]() {
            for (;;) {
                const std::size_t index = next.fetch_add(1);
                if (index >= inputs.size()) return;
                {
                    std::lock_guard<std::mutex> lock(failure_mutex);
                    if (failure) return;
                }
                try {
                    results[index] = function(inputs[index]);
                } catch (...) {
                    std::lock_guard<std::mutex> lock(failure_mutex);
                    if (!failure) failure = std::current_exception();
                    return;
                }
            }
        });
    }

    for (auto& worker : workers) worker.join();
    if (failure) std::rethrow_exception(failure);
    return results;
}

inline std::string lower(std::string value) {
    std::transform(value.begin(), value.end(), value.begin(),
                   [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    return value;
}

inline std::string sha256_hex(const std::string& data) {
    unsigned char digest[SHA256_DIGEST_LENGTH];
    SHA256(reinterpret_cast<const unsigned char*>(data.data()), data.size(), digest);
    std::ostringstream output;
    output << std::hex << std::setfill('0');
    for (unsigned char byte : digest) output << std::setw(2) << static_cast<unsigned>(byte);
    return output.str();
}

inline bool is_blank(const std::string& value) {
    for (unsigned char byte : value) {
        if (byte != ' ' && byte != '\t' && byte != '\n' && byte != '\r' &&
            byte != '\f' && byte != '\v') {
            return false;
        }
    }
    return true;
}

inline void write_private(const std::filesystem::path& path, const std::string& data) {
    const int fd = ::open(path.c_str(), O_CREAT | O_EXCL | O_WRONLY, 0600);
    if (fd < 0) {
        throw std::runtime_error("failed to create private source file: " + path.string());
    }

    std::size_t written = 0;
    while (written < data.size()) {
        const ssize_t count = ::write(fd, data.data() + written, data.size() - written);
        if (count < 0) {
            if (errno == EINTR) continue;
            ::close(fd);
            throw std::runtime_error("failed to write private source file: " + path.string());
        }
        written += static_cast<std::size_t>(count);
    }

    if (::close(fd) != 0) {
        throw std::runtime_error("failed to close private source file: " + path.string());
    }
}

inline std::string path_suffix_lower(const std::string& path) {
    return lower(std::filesystem::path(path).extension().string());
}

inline std::string basename(const std::string& path) {
    return std::filesystem::path(path).filename().string();
}

inline std::string stem(const std::string& path) {
    return std::filesystem::path(path).stem().string();
}

inline bool valid_oid(const std::string& oid) {
    if (oid.size() != 40) return false;
    return std::all_of(oid.begin(), oid.end(), [](unsigned char c) {
        return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f');
    });
}

} // namespace git_source_inventory_detail

template <typename Manager>
InventoryJson snapshot(Manager& manager,
                       const InventoryJson& run_id,
                       const InventoryJson& run_attempt,
                       const InventoryJson& workflow_sha) {
    using namespace git_source_inventory_detail;

    struct Repository {
        std::string name;
        InventoryJson source;
    };

    std::vector<Repository> repositories;
    for (const auto& source : manager.QUELLEN) {
        repositories.push_back({source.at("repo").get<std::string>(), source});
    }

    auto repository_results = parallel_map(repositories, 3, [&](const Repository& repository) {
        const std::string& name = repository.name;
        const std::filesystem::path mirror =
            std::filesystem::path(manager.QUELLEN_DIR) / (name + ".git");

        const std::string refs_output = git(
            mirror, {"for-each-ref", "--format=%(refname:strip=2)%00%(objectname)",
                     "refs/heads"});

        std::vector<std::pair<std::string, std::string>> selected;
        for (const auto& line : split_lines(refs_output)) {
            const std::size_t separator = line.find('\0');
            if (separator == std::string::npos) continue;
            const std::string branch = line.substr(0, separator);
            const std::string commit = line.substr(separator + 1);

            bool include = false;
            const auto& requested = repository.source.at("branches");
            if (requested.is_string() && requested.get<std::string>() == "alle") {
                include = true;
            } else if (requested.is_array()) {
                include = std::find(requested.begin(), requested.end(), branch) != requested.end();
            }
            if (include) selected.emplace_back(branch, commit);
        }

        auto branch_results = parallel_map(
            selected, 2, [&](const std::pair<std::string, std::string>& item) {
                const std::string& branch = item.first;
                const std::string& commit = item.second;
                std::vector<std::string> paths;

                const std::string tree = git(
                    mirror, {"ls-tree", "-r", "-z", "--full-tree", commit});
                for (const auto& entry : split_nul(tree)) {
                    if (entry.empty()) continue;
                    const std::size_t tab = entry.find('\t');
                    if (tab == std::string::npos) continue;
                    const std::string metadata = entry.substr(0, tab);
                    const std::string path = entry.substr(tab + 1);
                    const auto fields = split(metadata, ' ');
                    if (fields.size() < 2 || fields[1] != "blob") continue;
                    if (basename(path) == "test-skill-contract.py") continue;
                    if (manager.QUELLSPRACHEN.contains(path_suffix_lower(path))) {
                        paths.push_back(path);
                    }
                }

                InventoryJson details;
                details["commit"] = commit;
                details["paths"] = paths;
                return std::make_pair(branch, details);
            });

        InventoryJson branches = InventoryJson::object();
        for (auto& result : branch_results) branches[result.first] = std::move(result.second);

        bool complete = !branches.empty();
        const auto& requested = repository.source.at("branches");
        if (complete && !(requested.is_string() && requested.get<std::string>() == "alle")) {
            std::set<std::string> requested_set;
            if (requested.is_array()) {
                for (const auto& branch : requested) requested_set.insert(branch.get<std::string>());
            }
            std::set<std::string> actual_set;
            for (auto it = branches.begin(); it != branches.end(); ++it) {
                actual_set.insert(it.key());
            }
            complete = requested_set == actual_set;
        }
        if (!complete) throw std::runtime_error("incomplete source branches");

        return std::make_pair(name, branches);
    });

    InventoryJson repository_index = InventoryJson::object();
    for (auto& result : repository_results) {
        repository_index[result.first] = std::move(result.second);
    }

    return InventoryJson{
        {"version", 1},
        {"run_id", run_id},
        {"run_attempt", run_attempt},
        {"workflow_sha", workflow_sha},
        {"repositories", std::move(repository_index)}
    };
}

template <typename Manager>
std::tuple<InventoryJson, InventoryJson, InventoryJson> prepare_git_sources(
    Manager& manager,
    const std::filesystem::path& directory,
    const InventoryJson& state,
    const std::string& priority,
    long long count,
    const InventoryJson& run_id,
    const InventoryJson& run_attempt,
    const InventoryJson& workflow_sha) {
    using namespace git_source_inventory_detail;

    std::filesystem::create_directories(manager.QUELLEN_DIR);

    std::vector<InventoryJson> source_list;
    for (const auto& source : manager.QUELLEN) source_list.push_back(source);

    parallel_map(source_list, 3, [&](const InventoryJson& source) {
        const std::string repo = source.at("repo").get<std::string>();
        const std::filesystem::path mirror =
            std::filesystem::path(manager.QUELLEN_DIR) / (repo + ".git");

        if (std::filesystem::exists(mirror)) {
            const std::string result = run_process(
                {"git", "-C", mirror.string(), "remote", "update", "--prune"});
            (void)result;
        } else {
            const std::string url = "https://github.com/" +
                                    std::string(manager.GITHUB_BENUTZER) + "/" + repo + ".git";
            const std::string result = run_process(
                {"git", "clone", "--mirror", "--filter=blob:none", url, mirror.string()});
            (void)result;
        }
        return true;
    });

    InventoryJson index = snapshot(manager, run_id, run_attempt, workflow_sha);

    struct Branch {
        std::string repo;
        std::string branch;
        std::string commit;
    };
    std::vector<Branch> branches;
    for (auto repository = index.at("repositories").begin();
         repository != index.at("repositories").end(); ++repository) {
        for (auto branch = repository.value().begin();
             branch != repository.value().end(); ++branch) {
            branches.push_back(
                {repository.key(), branch.key(), branch.value().at("commit").get<std::string>()});
        }
    }

    using Record = std::tuple<std::string, std::string, std::string, std::string,
                              std::string, std::string>;
    auto branch_records = parallel_map(branches, 6, [&](const Branch& branch) {
        const std::filesystem::path mirror =
            std::filesystem::path(manager.QUELLEN_DIR) / (branch.repo + ".git");
        std::vector<Record> records;

        const std::string tree = git(
            mirror, {"ls-tree", "-r", "-z", "--full-tree", branch.commit});
        for (const auto& entry : split_nul(tree)) {
            if (entry.empty()) continue;
            const std::size_t tab = entry.find('\t');
            if (tab == std::string::npos) continue;

            const auto metadata = split(entry.substr(0, tab), ' ');
            if (metadata.size() != 3) continue;
            const std::string& mode = metadata[0];
            const std::string& kind = metadata[1];
            const std::string& oid = metadata[2];
            if (kind != "blob" || (mode != "100644" && mode != "100755")) continue;

            std::string path = entry.substr(tab + 1);
            std::replace(path.begin(), path.end(), '\\', '/');

            const std::string suffix = path_suffix_lower(path);
            const auto language_it = manager.QUELLSPRACHEN.find(suffix);
            if (basename(path) == "test-skill-contract.py" ||
                language_it == manager.QUELLSPRACHEN.end()) {
                continue;
            }

            bool excluded = false;
            const std::string searchable = "/" + path;
            for (const auto& pattern : manager.AUSSCHLUSS) {
                if (searchable.find(pattern) != std::string::npos) {
                    excluded = true;
                    break;
                }
            }
            if (excluded) continue;

            if (!valid_oid(oid)) {
                throw std::runtime_error("invalid Git blob identity");
            }
            records.emplace_back(branch.repo, branch.branch, branch.commit, path,
                                 language_it->second, oid);
        }
        return records;
    });

    std::vector<Record> sources;
    for (auto& records : branch_records) {
        sources.insert(sources.end(),
                       std::make_move_iterator(records.begin()),
                       std::make_move_iterator(records.end()));
    }

    InventoryJson grouped = InventoryJson::object();
    for (const auto& record : sources) {
        const auto& [repo, branch, commit, path, language, oid] = record;
        auto found = grouped.find(oid);
        if (found == grouped.end()) {
            InventoryJson item{
                {"blob", oid},
                {"repo", repo},
                {"commit", commit},
                {"path", path},
                {"sprache", language},
                {"herkunft", InventoryJson::array()},
                {"prioritaet", manager._prioritaet(path, language)}
            };
            grouped[oid] = std::move(item);
            found = grouped.find(oid);
        }
        found->at("herkunft").push_back(repo + "@" + branch + ":" + path);
    }

    const std::map<std::string, int> rank{{"high", 0}, {"medium", 1}, {"low", 2}};
    std::vector<InventoryJson> candidates;
    for (auto item = grouped.begin(); item != grouped.end(); ++item) {
        const InventoryJson& value = item.value();
        if (priority == "alle" || value.at("prioritaet") == priority) {
            candidates.push_back(value);
        }
    }

    std::stable_sort(candidates.begin(), candidates.end(),
                     [&](const InventoryJson& left, const InventoryJson& right) {
        const std::string left_priority = left.at("prioritaet").get<std::string>();
        const std::string right_priority = right.at("prioritaet").get<std::string>();
        const int left_rank = rank.contains(left_priority) ? rank.at(left_priority) : 0;
        const int right_rank = rank.contains(right_priority) ? rank.at(right_priority) : 0;
        if (left_rank != right_rank) return left_rank < right_rank;
        return basename(left.at("path").get<std::string>()) <
               basename(right.at("path").get<std::string>());
    });

    InventoryJson cursor;
    if (state.contains("auswahl_blob_cursor") &&
        state.at("auswahl_blob_cursor").is_object() &&
        state.at("auswahl_blob_cursor").contains(priority)) {
        cursor = state.at("auswahl_blob_cursor").at(priority);
    }

    if (!cursor.is_null() && cursor.is_string() && !cursor.get<std::string>().empty()) {
        const std::string cursor_blob = cursor.get<std::string>();
        auto position = std::find_if(candidates.begin(), candidates.end(),
                                     [&](const InventoryJson& item) {
            return item.at("blob").get<std::string>() == cursor_blob;
        });
        if (position != candidates.end()) {
            std::rotate(candidates.begin(), std::next(position), candidates.end());
        }
    }

    if (count < 0) {
        const long long endpoint = std::max<long long>(
            0, static_cast<long long>(candidates.size()) + count);
        candidates.resize(static_cast<std::size_t>(endpoint));
    } else if (static_cast<unsigned long long>(count) < candidates.size()) {
        candidates.resize(static_cast<std::size_t>(count));
    }
    const std::vector<InventoryJson>& selected = candidates;

    InventoryJson by_repo = InventoryJson::object();
    for (const auto& item : selected) {
        const std::string repo = item.at("repo").get<std::string>();
        if (!by_repo.contains(repo)) by_repo[repo] = InventoryJson::array();
        by_repo[repo].push_back(item);
    }

    std::vector<std::pair<std::string, InventoryJson>> repo_items;
    for (auto it = by_repo.begin(); it != by_repo.end(); ++it) {
        repo_items.emplace_back(it.key(), it.value());
    }

    auto blob_results = parallel_map(
        repo_items, 3, [&](const std::pair<std::string, InventoryJson>& pair) {
            const std::string& repo = pair.first;
            const InventoryJson& items = pair.second;
            const std::filesystem::path mirror =
                std::filesystem::path(manager.QUELLEN_DIR) / (repo + ".git");

            std::string requested;
            for (const auto& item : items) {
                requested += item.at("blob").get<std::string>() + "\n";
            }
            const auto checks = split_lines(git(
                mirror,
                {"cat-file", "--batch-check=%(objectname) %(objecttype) %(objectsize)"},
                requested));

            if (checks.size() != items.size()) {
                throw std::runtime_error("incomplete Git blob metadata");
            }

            struct Eligible {
                InventoryJson item;
                std::size_t size;
            };
            std::vector<Eligible> eligible;
            for (std::size_t i = 0; i < items.size(); ++i) {
                const auto fields = split(checks[i], ' ');
                std::vector<std::string> nonempty;
                for (const auto& field : fields) {
                    if (!field.empty()) nonempty.push_back(field);
                }
                const std::string blob = items[i].at("blob").get<std::string>();
                if (nonempty.size() != 3 || nonempty[0] != blob ||
                    nonempty[1] != "blob") {
                    throw std::runtime_error("invalid Git blob metadata");
                }

                std::size_t size = 0;
                try {
                    size = static_cast<std::size_t>(std::stoull(nonempty[2]));
                } catch (...) {
                    throw std::runtime_error("invalid Git blob metadata");
                }
                if (size <= static_cast<std::size_t>(manager.MAX_BYTES)) {
                    eligible.push_back({items[i], size});
                }
            }

            std::vector<std::pair<std::string, std::string>> loaded;
            if (eligible.empty()) return loaded;

            requested.clear();
            for (const auto& entry : eligible) {
                requested += entry.item.at("blob").get<std::string>() + "\n";
            }
            const std::string output = git(mirror, {"cat-file", "--batch"}, requested);
            std::size_t offset = 0;

            for (const auto& entry : eligible) {
                const std::size_t line_end = output.find('\n', offset);
                if (line_end == std::string::npos) {
                    throw std::runtime_error("invalid Git blob response");
                }
                const std::string header = output.substr(offset, line_end - offset);
                offset = line_end + 1;

                std::vector<std::string> fields;
                for (const auto& field : split(header, ' ')) {
                    if (!field.empty()) fields.push_back(field);
                }
                const std::string blob = entry.item.at("blob").get<std::string>();
                if (fields.size() != 3 || fields[0] != blob || fields[1] != "blob") {
                    throw std::runtime_error("invalid Git blob response");
                }

                std::size_t response_size = 0;
                try {
                    response_size = static_cast<std::size_t>(std::stoull(fields[2]));
                } catch (...) {
                    throw std::runtime_error("invalid Git blob response");
                }
                if (response_size != entry.size || response_size > output.size() - offset) {
                    throw std::runtime_error("invalid Git blob response");
                }

                std::string raw = output.substr(offset, response_size);
                offset += response_size;
                if (offset >= output.size() || output[offset] != '\n') {
                    throw std::runtime_error("incomplete Git blob response");
                }
                ++offset;
                loaded.emplace_back(blob, std::move(raw));
            }
            return loaded;
        });

    std::unordered_map<std::string, std::string> loaded;
    for (const auto& results : blob_results) {
        for (const auto& result : results) loaded[result.first] = result.second;
    }

    const std::filesystem::path source_dir = directory / "sources";
    const bool created = std::filesystem::create_directories(source_dir);
    if (created) {
        ::chmod(source_dir.c_str(), 0700);
    }

    InventoryJson inventory = InventoryJson::array();
    for (const auto& item : selected) {
        const std::string blob = item.at("blob").get<std::string>();
        const auto raw_it = loaded.find(blob);
        if (raw_it == loaded.end() || is_blank(raw_it->second) ||
            manager.enthaelt_zugangsdaten(raw_it->second)) {
            continue;
        }

        const std::string& raw = raw_it->second;
        const std::string digest = sha256_hex(raw);
        const std::filesystem::path target = source_dir / digest;
        if (!std::filesystem::exists(target)) {
            write_private(target, raw);
        }

        const std::string path = item.at("path").get<std::string>();
        inventory.push_back(InventoryJson{
            {"hash", digest.substr(0, 16)},
            {"name", basename(path)},
            {"stamm", stem(path)},
            {"sprache", item.at("sprache")},
            {"bytes", raw.size()},
            {"pfad", target.string()},
            {"herkunft", item.at("herkunft")},
            {"prioritaet", item.at("prioritaet")},
            {"css_only", false},
            {"source_blob", blob},
            {"source_repo", item.at("repo")},
            {"source_commit", item.at("commit")},
            {"source_path", path},
            {"source_sha256", digest}
        });
    }

    InventoryJson last_selected = nullptr;
    if (!selected.empty()) {
        last_selected = selected.back().at("blob");
    }

    return {std::move(index), std::move(inventory), std::move(last_selected)};
}
