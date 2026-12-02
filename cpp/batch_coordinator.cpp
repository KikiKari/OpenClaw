// abstraction-provenance: {"artifact_sha256": "9d0072bf206e0f2d625953a3635644e7762155d3df6c2f6e08d07d7cfdd9e464", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "cpp"}
// batch_coordinator.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <set>
#include <chrono>
#include <thread>
#include <functional>
#include <memory>
#include <future>
#include <algorithm>
#include <stdexcept>
#include <cstdint>
#include <unordered_map>
#include <sstream>

// Forward declarations for external modules (to be implemented or linked)
namespace batch_executor {
    std::pair<std::string, std::map<std::string, std::string>> execute_or_resume(
        const std::string& run_id, int attempt,
        const std::map<std::string, std::string>& job,
        void* transport);
}

namespace batch_preparer {
    class Manager {
    public:
        std::map<std::string, bool> node_hat_reserve(
            const std::string& node, const std::string& device_id,
            const std::map<std::string, size_t>& free_space);
        std::map<std::string, size_t> node_speicherstatus();
        static std::shared_ptr<Manager> load_manager();
    };

    std::vector<std::map<std::string, std::string>> prepare(
        const std::map<std::string, std::string>& manifest,
        const std::string& token, void* transport);
}

namespace batch_state {
    void register_batch(const std::map<std::string, std::string>& manifest);
    std::map<std::string, std::string> get_job(
        const std::string& run_id, int attempt, const std::string& job_id);
    void register_job(
        const std::string& run_id, int attempt,
        const std::map<std::string, std::string>& job);
    void register_excluded(
        const std::string& run_id, int attempt,
        const std::map<std::string, std::string>& job);
    std::map<std::string, std::string> reassign_pending(
        const std::string& run_id, int attempt,
        const std::string& job_id, const std::string& target_node,
        const std::string& device_id);
}

namespace dependabot_monitor {
    void init(void* db_connection);
    void health(const std::string& provider, const std::string& scope, const std::string& state);
}

namespace observation_queue {
    class Connection {
    public:
        virtual ~Connection() = default;
        // Placeholder for RAII connection
    };
    std::unique_ptr<Connection> connect();
}

namespace github_actions_inbox {
    void validate_jobs(const std::vector<std::map<std::string, std::string>>& jobs, int count);
}

// Helper: split string by delimiter
std::vector<std::string> split(const std::string& s, char delimiter) {
    std::vector<std::string> tokens;
    std::string token;
    std::istringstream tokenStream(s);
    while (std::getline(tokenStream, token, delimiter)) {
        tokens.push_back(token);
    }
    return tokens;
}

// Helper: get current monotonic time in seconds
double monotonic_time() {
    auto now = std::chrono::steady_clock::now();
    auto duration = now.time_since_epoch();
    return std::chrono::duration<double>(duration).count();
}

// Helper: get current time in seconds since epoch
int64_t time_time() {
    return std::chrono::duration_cast<std::chrono::seconds>(
        std::chrono::system_clock::now().time_since_epoch()).count();
}

// Simulate transport.available() -> map<string, any>
std::map<std::string, std::string> transport_available(void* transport) {
    // This would be implemented based on actual transport interface
    // Returning dummy for now; actual logic depends on transport
    return {};
}

// Simulate db interface
class Database {
public:
    struct Row {
        std::string scope;
        std::string state;
        int64_t updated_at;
    };

    virtual std::vector<Row> execute_query(const std::string& query, const std::string& pattern) = 0;
    virtual ~Database() = default;
};

// Global state: _last_rebalance
static std::map<std::pair<std::string, int>, double> _last_rebalance;

void rebalance_pending(
    const std::string& run_id,
    int attempt,
    std::map<std::string, std::map<std::string, std::string>>& records,
    void* transport,
    const std::set<std::string>& blocked) {
    double now = monotonic_time();
    auto key = std::make_pair(run_id, attempt);
    if (now - _last_rebalance[key] < 60) {
        return;
    }
    _last_rebalance[key] = now;

    std::vector<std::map<std::string, std::string>> pending;
    for (const auto& [jid, record] : records) {
        if (record.at("status") == "pending") {
            pending.push_back(record);
        }
    }
    if (pending.empty()) return;

    try {
        auto availability = transport_available(transport);
        std::map<std::string, std::string> node_ids;
        auto it = availability.find("node_ids");
        if (it != availability.end()) {
            // Simplified: assume node_ids is a string-encoded map
            // In practice, parse JSON or structured format
        }

        auto manager = batch_preparer::Manager::load_manager();
        auto free = manager->node_speicherstatus();

        std::vector<std::string> supported_nodes = {"node1", "node2", "node3", "node4", "node5", "node6"};
        std::vector<std::string> supported;
        for (const auto& node : supported_nodes) {
            if (blocked.count(node)) continue;
            auto avail_it = availability.find(node);
            if (avail_it == availability.end() || avail_it->second != "true") continue;
            auto node_id_it = node_ids.find(node);
            if (node_id_it == node_ids.end() || node_id_it->second.empty()) continue;
            if (!manager->node_hat_reserve(node, node_id_it->second, free)) continue;
            supported.push_back(node);
        }

        if (supported.empty()) {
            dependabot_monitor::health("gateway_batch", run_id + "/" + std::to_string(attempt), "node_pending_no_eligible_target");
            return;
        }

        std::map<std::string, int> counts;
        for (const auto& node : supported) {
            counts[node] = 0;
        }
        for (const auto& record : records) {
            const auto& job = record.second.at("job");
            auto selected_node_it = record.second.find("selected_node");
            if (selected_node_it != record.second.end() && selected_node_it->second == "pending") {
                counts[selected_node_it->second]++;
            }
        }

        std::map<std::string, int> source_counts;
        for (const auto& record : records) {
            const auto& job = record.second.at("job");
            auto sha_it = record.second.find("source_sha256");
            if (sha_it != record.second.end()) {
                source_counts[sha_it->second]++;
            }
        }

        for (auto& record : records) {
            if (record.second.at("status") != "pending") continue;
            auto& job = record.second["job"];
            std::string old_node;
            auto old_it = job.find("selected_node");
            if (old_it != job.end()) old_node = old_it->second;

            std::string text;
            auto text_it = job.find("source_text");
            if (text_it != job.end()) text = text_it->second;
            if (text.empty()) continue;

            size_t weight = text.size();
            std::string sha;
            auto sha_it = job.find("source_sha256");
            if (sha_it != job.end()) {
                weight *= source_counts[sha_it->second];
            }

            std::vector<std::string> choices = {"node1", "node2", "node3", "node4", "node5", "node6"};
            std::vector<std::string> eligible;
            std::string contract_ver = job["source_contract_version"];
            for (const auto& node : choices) {
                if (std::find(supported.begin(), supported.end(), node) == supported.end()) continue;
                if (contract_ver == "2" && node != "node2" && node != "node3" && node != "node4" && node != "node6") continue;
                eligible.push_back(node);
            }
            if (eligible.empty()) continue;

            std::string target = *std::min_element(eligible.begin(), eligible.end(),
                [&](const std::string& a, const std::string& b) { return counts[a] < counts[b]; });

            bool current_valid = false;
            if (!old_node.empty() && std::find(eligible.begin(), eligible.end(), old_node) != eligible.end()) {
                auto dev_it = node_ids.find(old_node);
                auto sel_dev_it = job.find("selected_device_id");
                if (sel_dev_it != job.end() && dev_it != node_ids.end() && sel_dev_it->second == dev_it->second) {
                    current_valid = true;
                }
            }

            if (current_valid && (old_node == target || counts[old_node] <= counts[target] + 1)) {
                continue;
            }

            auto node_id_it = node_ids.find(target);
            if (node_id_it == node_ids.end()) continue;

            auto moved = batch_state::reassign_pending(run_id, attempt, job["job_id"], target, node_id_it->second);
            if (!moved.empty()) {
                if (!old_node.empty()) counts[old_node]--;
                counts[target]++;
                job = moved;
            }
        }
    } catch (...) {
        dependabot_monitor::health("gateway_batch", run_id + "/" + std::to_string(attempt), "node_pending_rebalance_unavailable");
        return;
    }
}

std::vector<std::map<std::string, std::string>> process(
    std::map<std::string, std::string> manifest,
    const std::string& token,
    void* transport) {

    // Extract jobs and count
    // Note: In Python, manifest["jobs"] is a list of dicts.
    // We assume here that manifest contains a serialized form or is passed differently.
    // For clarity, we redefine the structure.

    // Redefine manifest to hold proper types
    struct Job {
        std::string job_id;
        std::string source_sha256;
        std::string source_language;
        std::string target_language;
        std::string source_text;
        std::string source_contract_version;
        std::string excluded_reason;
    };

    std::vector<Job> jobs;
    int count = std::stoi(manifest["count"]);
    std::string run_id = manifest["run_id"];
    int attempt = std::stoi(manifest["run_attempt"]);

    // Simulate parsing jobs from manifest
    // This part depends on how manifest is structured. Assuming JSON-like input in practice.
    // For now, we assume jobs are passed separately.

    // Placeholder: reconstruct jobs from manifest
    // In real code, you'd parse from JSON or another format
    github_actions_inbox::validate_jobs(jobs, count);
    batch_state::register_batch(manifest);

    std::map<std::string, std::map<std::string, std::string>> existing;
    std::vector<Job> new_items;

    for (const auto& job : jobs) {
        auto record = batch_state::get_job(run_id, attempt, job.job_id);
        if (record.empty()) {
            new_items.push_back(job);
        } else {
            auto original = record;
            auto excluded_it = original.find("excluded_reason");
            if (excluded_it != original.end()) {
                if (excluded_it->second == "source_contains_credentials" ||
                    excluded_it->second == "source_too_large" ||
                    excluded_it->second == "source_invalid_utf8" ||
                    excluded_it->second == "source_target_ineligible" ||
                    excluded_it->second == "source_empty") {
                    dependabot_monitor::health("gateway_worker",
                        run_id + "/" + std::to_string(attempt) + "/" + job.job_id,
                        excluded_it->second);
                }
            }
            if (original["source_sha256"] != job.source_sha256 ||
                original["source_language"] != job.source_language ||
                original["target_language"] != job.target_language) {
                throw std::runtime_error("persisted job does not match request");
            }
            existing[job.job_id] = original;
        }
    }

    if (!new_items.empty()) {
        std::map<std::string, std::string> new_manifest = manifest;
        std::vector<Job> new_jobs = new_items;
        // Convert back to list for prepare
        for (auto& job : batch_preparer::prepare(new_manifest, token, transport)) {
            auto excluded_it = job.find("excluded_reason");
            if (excluded_it != job.end()) {
                if (excluded_it->second == "source_contains_credentials" ||
                    excluded_it->second == "source_too_large" ||
                    excluded_it->second == "source_invalid_utf8" ||
                    excluded_it->second == "source_target_ineligible" ||
                    excluded_it->second == "source_empty") {
                    batch_state::register_excluded(run_id, attempt, job);
                    dependabot_monitor::health("gateway_worker",
                        run_id + "/" + std::to_string(attempt) + "/" + job["job_id"],
                        excluded_it->second);
                }
            } else {
                batch_state::register_job(run_id, attempt, job);
            }
            existing[job["job_id"]] = job;
        }
    }

    std::map<std::string, std::map<std::string, std::string>> records;
    for (const auto& job : jobs) {
        records[job.job_id] = batch_state::get_job(run_id, attempt, job.job_id);
    }

    auto db = observation_queue::connect();
    dependabot_monitor::init(db.get());

    // Simulate DB query
    std::vector<Database::Row> failures;
    std::vector<Database::Row> credit_row;

    std::set<std::string> blocked;
    std::map<std::string, int64_t> billing_latest;

    for (const auto& row : failures) {
        std::vector<std::string> parts = split(row.scope, '/');
        std::string jid = parts.back();
        if (records.find(jid) == records.end() || records[jid]["status"] != "failed") continue;
        auto node_it = records[jid]["job"].find("selected_node");
        std::string node = (node_it != records[jid]["job"].end()) ? node_it->second : "";
        if (row.state == "provider_authentication" || row.state == "provider_permission") {
            blocked.insert(node);
        } else if (row.state == "provider_billing") {
            billing_latest[node] = std::max(billing_latest[node], row.updated_at);
        }
    }

    int64_t now = time_time();
    bool credit_fresh = false;
    int64_t credit_timestamp = 0;
    if (!credit_row.empty()) {
        credit_fresh = (credit_row[0].state == "ok" && now - credit_row[0].updated_at <= 900);
        credit_timestamp = credit_row[0].updated_at;
    }

    std::set<std::string> recovering;
    for (const auto& [node, stamp] : billing_latest) {
        if (credit_fresh && credit_timestamp > stamp && blocked.count(node) == 0) {
            recovering.insert(node);
        }
    }

    blocked.insert(billing_latest.begin(), billing_latest.end());
    for (const auto& node : recovering) {
        blocked.erase(node);
    }

    if (!recovering.empty()) {
        try {
            auto recovery_availability = transport_available(transport);
            std::map<std::string, std::string> recovery_ids;
            auto it = recovery_availability.find("node_ids");
            if (it != recovery_availability.end()) {
                // parse
            }
            auto manager = batch_preparer::Manager::load_manager();
            auto recovery_space = manager->node_speicherstatus();

            for (const auto& node : recovering) {
                auto device_it = recovery_ids.find(node);
                std::string device = (device_it != recovery_ids.end()) ? device_it->second : "";
                if (recovery_availability[node] != "true" || device.empty()) {
                    blocked.insert(node);
                    continue;
                }
                bool invalid_device = false;
                for (const auto& [jid, record] : records) {
                    if (record.at("status") == "pending") {
                        auto sel_node = record["job"].find("selected_node");
                        auto sel_dev = record["job"].find("selected_device_id");
                        if (sel_node != record["job"].end() && sel_node->second == node &&
                            sel_dev != record["job"].end() && sel_dev->second != device) {
                            invalid_device = true;
                            break;
                        }
                    }
                }
                if (invalid_device || !manager->node_hat_reserve(node, device, recovery_space)) {
                    blocked.insert(node);
                }
            }
        } catch (...) {
            for (const auto& node : recovering) {
                blocked.insert(node);
            }
        }
    }

    if (!blocked.empty()) {
        try {
            auto availability = transport_available(transport);
            std::map<std::string, std::string> node_ids;
            auto it = availability.find("node_ids");
            if (it != availability.end()) {
                // parse
            }
            auto manager = batch_preparer::Manager::load_manager();
            auto free = manager->node_speicherstatus();

            std::vector<std::string> candidates_list = {"node1", "node2", "node3", "node4", "node5", "node6"};
            std::vector<std::string> candidates;
            for (const auto& node : candidates_list) {
                if (blocked.count(node)) continue;
                if (availability[node] != "true") continue;
                auto id_it = node_ids.find(node);
                if (id_it == node_ids.end() || id_it->second.empty()) continue;
                if (!manager->node_hat_reserve(node, id_it->second, free)) continue;
                candidates.push_back(node);
            }

            std::map<std::string, int> load;
            for (const auto& node : candidates) load[node] = 0;
            for (const auto& [jid, record] : records) {
                if (record.at("status") == "pending") {
                    auto node_it = record["job"].find("selected_node");
                    if (node_it != record["job"].end()) {
                        load[node_it->second]++;
                    }
                }
            }

            bool has_blocked_pending = false;
            for (const auto& [jid, record] : records) {
                if (record.at("status") == "pending") {
                    auto node_it = record["job"].find("selected_node");
                    if (node_it != record["job"].end() && blocked.count(node_it->second)) {
                        has_blocked_pending = true;
                        break;
                    }
                }
            }

            if (candidates.empty() && has_blocked_pending) {
                dependabot_monitor::health("gateway_batch", run_id + "/" + std::to_string(attempt), "node_pending_no_eligible_target");
            }

            for (const auto& job : jobs) {
                std::string jid = job.job_id;
                auto record_it = records.find(jid);
                if (record_it == records.end()) continue;
                auto& record = record_it->second;
                if (record["status"] != "pending") continue;
                auto sel_node_it = record["job"].find("selected_node");
                if (sel_node_it == record["job"].end() || blocked.count(sel_node_it->second) == 0) continue;

                std::vector<std::string> supported = candidates;
                std::string contract_ver = job.source_contract_version;
                if (contract_ver == "2") {
                    std::vector<std::string> filtered;
                    for (const auto& node : supported) {
                        if (node == "node2" || node == "node3" || node == "node4" || node == "node6") {
                            filtered.push_back(node);
                        }
                    }
                    supported = std::move(filtered);
                }
                if (supported.empty()) continue;

                std::string node = *std::min_element(supported.begin(), supported.end(),
                    [&](const std::string& a, const std::string& b) { return load[a] < load[b]; });

                auto node_id_it = node_ids.find(node);
                if (node_id_it == node_ids.end()) continue;

                auto changed = batch_state::reassign_pending(run_id, attempt, jid, node, node_id_it->second);
                if (!changed.empty()) {
                    existing[jid] = changed;
                    record["job"] = changed;
                    load[node]++;
                }
            }
        } catch (...) {
            // Keep blocked pending jobs and retry after the next health check.
        }
    }

    rebalance_pending(run_id, attempt, records, transport, blocked);

    for (const auto& [jid, record] : records) {
        if (record.at("status") == "pending") {
            existing[jid] = record.at("job");
        }
    }

    std::map<std::string, std::vector<std::string>> groups;
    for (const auto& job : jobs) {
        std::string jid = job.job_id;
        auto record_it = records.find(jid);
        if (record_it == records.end()) continue;
        const auto& record = record_it->second;
        if (record.at("status") != "pending") {
            auto status = record.at("status");
            if (!((status == "completed" || status == "failed") && record.find("released") == record.end())) {
                auto node_it = record.at("job").find("selected_node");
                if (node_it != record.at("job").end()) {
                    groups[node_it->second].push_back(jid);
                }
            }
        }
    }

    auto reconcile_group = [&](const std::vector<std::string>& ids) {
        std::vector<std::pair<std::string, std::map<std::string, std::string>>> result;
        for (const auto& jid : ids) {
            auto record = batch_executor::execute_or_resume(run_id, attempt, existing.at(jid), transport);
            result.emplace_back(jid, record.second);
        }
        return result;
    };

    if (!groups.empty()) {
        std::vector<std::future<std::vector<std::pair<std::string, std::map<std::string, std::string>>>>> futures;
        std::vector<std::thread> threads;
        int max_workers = std::min(6, static_cast<int>(groups.size()));
        auto it = groups.begin();
        for (int i = 0; i < max_workers && it != groups.end(); ++i, ++it) {
            futures.push_back(std::async(std::launch::async, reconcile_group, it->second));
        }
        for (auto& future : futures) {
            auto group = future.get();
            for (const auto& [jid, record] : group) {
                records[jid] = record;
            }
        }
    }

    std::set<std::string> busy;
    for (const auto& [jid, record] : records) {
        auto status = record.at("status");
        if (status == "submitted" || status == "unknown" ||
            ((status == "completed" || status == "failed") && record.find("released") == record.end())) {
            auto node_it = record.at("job").find("selected_node");
            if (node_it != record.at("job").end()) {
                busy.insert(node_it->second);
            }
        }
    }
    busy.insert(blocked.begin(), blocked.end());

    std::vector<std::string> candidates;
    for (const auto& job : jobs) {
        std::string jid = job.job_id;
        auto record_it = records.find(jid);
        if (record_it == records.end()) continue;
        const auto& record = record_it->second;
        if (record.at("status") != "pending") continue;
        auto node_it = record.at("job").find("selected_node");
        if (node_it == record.at("job").end()) continue;
        if (busy.count(node_it->second)) continue;
        busy.insert(node_it->second);
        candidates.push_back(jid);
    }

    auto submit = [&](const std::string& jid) {
        auto record = batch_executor::execute_or_resume(run_id, attempt, existing.at(jid), transport);
        return std::make_pair(jid, record.second);
    };

    if (!candidates.empty()) {
        std::vector<std::future<std::pair<std::string, std::map<std::string, std::string>>>> futures;
        int max_workers = std::min(6, static_cast<int>(candidates.size()));
        for (int i = 0; i < max_workers && i < candidates.size(); ++i) {
            futures.push_back(std::async(std::launch::async, submit, candidates[i]));
        }
        for (auto& future : futures) {
            auto [jid, record] = future.get();
            records[jid] = record;
        }
    }

    std::vector<std::map<std::string, std::string>> result;
    for (const auto& job : jobs) {
        result.push_back(records.at(job.job_id));
    }
    return result;
}
