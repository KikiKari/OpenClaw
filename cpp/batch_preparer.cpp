// abstraction-provenance: {"artifact_sha256": "9677a28829d71af79a3335ea7548452d1e08ddd4c693673f7f366eab2212228b", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "cpp"}
// batch_preparer.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <base64.hpp> // Assuming a base64 library like https://github.com/ReneNyffenegger/cpp-base64
#include <boost/algorithm/string.hpp>
#include <boost/filesystem.hpp>
#include <boost/uuid/uuid.hpp>
#include <boost/uuid/uuid_generators.hpp>
#include <boost/uuid/uuid_io.hpp>
#include <curl/curl.h>
#include <curlpp/cURLpp.hpp>
#include <curlpp/Options.hpp>
#include <curlpp/Exception.hpp>
#include <curlpp/Infos.hpp>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <memory>
#include <nlohmann/json.hpp>
#include <openssl/sha.h>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>
#include <Python.h>

namespace fs = std::filesystem;
using json = nlohmann::json;

// --- Helper functions and constants ---

const fs::path SCRIPTS = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts";

std::string sha256(const std::string& input) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256(reinterpret_cast<const unsigned char*>(input.c_str()), input.size(), hash);
    std::ostringstream oss;
    for (int i = 0; i < SHA256_DIGEST_LENGTH; ++i) {
        oss << std::hex << std::setfill('0') << std::setw(2) << static_cast<int>(hash[i]);
    }
    return oss.str();
}

std::string url_encode(const std::string& value) {
    return curlpp::escape(value);
}

std::string url_encode_query(const std::map<std::string, std::string>& params) {
    std::string query;
    bool first = true;
    for (const auto& [key, value] : params) {
        if (!first) query += "&";
        query += url_encode(key) + "=" + url_encode(value);
        first = false;
    }
    return query;
}

std::string api_json(const std::string& endpoint, const std::string& token) {
    try {
        curlpp::initialize();
        curlpp::Easy request;

        std::string url = "https://api.github.com" + endpoint;
        request.setOpt(new curlpp::options::Url(url));
        request.setOpt(new curlpp::options::HttpHeader({
            "Authorization: token " + token,
            "Accept: application/vnd.github.v3+json"
        }));

        std::ostringstream response;
        request.setOpt(new curlpp::options::WriteStream(&response));

        request.perform();
        long status_code;
        request.getInfo(curlpp::infos::ResponseCode(), status_code);
        if (status_code != 200) {
            throw std::runtime_error("GitHub API returned status code: " + std::to_string(status_code));
        }

        return response.str();
    } catch (const curlpp::Exception& e) {
        throw std::runtime_error("cURL error: " + std::string(e.what()));
    }
}

// --- Mocked Python modules and classes (simplified) ---

class ArtifactEvidence {
public:
    std::string repository;
    std::string path;
    std::string commit_sha;
    std::string content_sha256;
    std::string reason;

    ArtifactEvidence(const std::string& repo, const std::string& p, const std::string& commit,
                     const std::string& sha256, const std::string& r)
        : repository(repo), path(p), commit_sha(commit), content_sha256(sha256), reason(r) {}
};

class MockDB {
public:
    void assess_source_exclusion(const ArtifactEvidence& evidence) {
        // Mock implementation
    }

    bool is_credential_source_excluded(const ArtifactEvidence& evidence) {
        // Mock implementation
        return false;
    }

    void exclude_credential_source(const ArtifactEvidence& evidence) {
        // Mock implementation
    }

    void close() {}
};

class MockManager {
public:
    std::map<std::string, std::string> QUELLSPRACHEN = {
        {".py", "py"}, {".js", "js"}, {".cpp", "cpp"}, {".h", "cpp"}
    };
    std::map<std::string, std::map<std::string, std::string>> ZIELSPRACHEN = {
        {"py", {{"bezeichnung", "Python"}}},
        {"js", {{"bezeichnung", "JavaScript"}}},
        {"cpp", {{"bezeichnung", "C++"}}}
    };
    std::set<std::string> MODELLE = {"model1", "model2"};
    size_t MAX_BYTES = 1024 * 1024; // 1MB

    std::map<std::string, bool> node_speicherstatus() {
        return {{"node1", true}, {"node2", true}, {"node3", true}, {"node4", true}, {"node5", true}, {"node6", true}};
    }

    bool node_hat_reserve(const std::string& node, const std::string& device_id, const std::map<std::string, bool>& free) {
        return free.count(node) && free.at(node);
    }

    std::set<std::string> zielsprachen_fuer(const std::string& source_lang, const std::string& text) {
        // Simplified: return all languages except source
        std::set<std::string> langs;
        for (const auto& [lang, _] : ZIELSPRACHEN) {
            if (lang != source_lang) langs.insert(lang);
        }
        return langs;
    }

    std::string system_anweisung(const std::string& lang) {
        return "Translate the following text to " + lang + ".";
    }

    std::string markup_hinweis(const std::string& source_lang, const std::string& target_lang) {
        return "Keep all markup tags unchanged.";
    }

    bool enthaelt_zugangsdaten(const std::string& raw) {
        // Mock: detect credentials if the text contains "secret"
        return raw.find("secret") != std::string::npos;
    }
};

// --- Exception classes ---

class SourceExcluded : public std::runtime_error {
public:
    std::string reason;

    explicit SourceExcluded(const std::string& r)
        : std::runtime_error(r == "source_contains_credentials" ? "source contains excluded credentials" : r), reason(r) {}
};

// --- Helper functions for decision_policy and observation_queue ---

void assess_source_exclusion(MockDB& db, const ArtifactEvidence& evidence) {
    db.assess_source_exclusion(evidence);
}

bool is_credential_source_excluded(MockDB& db, const ArtifactEvidence& evidence) {
    return db.is_credential_source_excluded(evidence);
}

void exclude_credential_source(MockDB& db, const ArtifactEvidence& evidence) {
    db.exclude_credential_source(evidence);
}

// --- Mocked source_contract ---

std::map<std::string, std::string> propose(const std::string& text, const std::string& sha256, const std::string& lang) {
    // Mock: return empty correction
    return {};
}

// --- Main functions ---

std::unique_ptr<MockManager> load_manager() {
    // In real implementation, this would dynamically load the Python module.
    // For now, we return a mock manager.
    return std::make_unique<MockManager>();
}

std::string fetch_source(const json& item, const std::string& token, MockManager& manager) {
    std::string path = url_encode(item["source_path"]);
    std::map<std::string, std::string> query_params = {{"ref", item["source_commit"]}};
    std::string query = url_encode_query(query_params);
    std::string endpoint = "/repos/" + item["source_repository"] + "/contents/" + path + "?" + query;

    json data = json::parse(api_json(endpoint, token));
    if (data["type"] != "file" || data["encoding"] != "base64") {
        throw std::runtime_error("source content unavailable");
    }

    std::string raw_b64 = data["content"];
    std::string raw = base64_decode(raw_b64);

    if (sha256(raw) != item["source_sha256"]) {
        throw std::runtime_error("source identity mismatch");
    }

    std::string ext = fs::path(item["source_path"]).extension().string();
    boost::algorithm::to_lower(ext);
    if (manager.QUELLSPRACHEN.count(ext) == 0 || manager.QUELLSPRACHEN.at(ext) != item["source_language"]) {
        throw std::runtime_error("source language mismatch");
    }

    ArtifactEvidence evidence(item["source_repository"], item["source_path"], item["source_commit"], item["source_sha256"], "source_contains_credentials");

    if (raw.size() > manager.MAX_BYTES) {
        ArtifactEvidence large(evidence.repository, evidence.path, evidence.commit_sha, evidence.content_sha256, "source_too_large");
        MockDB db;
        assess_source_exclusion(db, large);
        throw SourceExcluded("source_too_large");
    }

    {
        MockDB db;
        if (is_credential_source_excluded(db, evidence)) {
            throw SourceExcluded("source_contains_credentials");
        }
        if (manager.enthaelt_zugangsdaten(raw)) {
            exclude_credential_source(db, evidence);
            throw SourceExcluded("source_contains_credentials");
        }
    }

    try {
        // UTF-8 validation
        for (size_t i = 0; i < raw.size(); ) {
            unsigned char c = raw[i];
            int len = 1;
            if ((c & 0x80) == 0) len = 1;
            else if ((c & 0xE0) == 0xC0) len = 2;
            else if ((c & 0xF0) == 0xE0) len = 3;
            else if ((c & 0xF8) == 0xF0) len = 4;
            else throw std::runtime_error("invalid UTF-8");

            if (i + len > raw.size()) throw std::runtime_error("invalid UTF-8");
            for (int j = 1; j < len; ++j) {
                if ((raw[i + j] & 0xC0) != 0x80) throw std::runtime_error("invalid UTF-8");
            }
            i += len;
        }
    } catch (const std::runtime_error&) {
        ArtifactEvidence invalid(evidence.repository, evidence.path, evidence.commit_sha, evidence.content_sha256, "source_invalid_utf8");
        MockDB db;
        assess_source_exclusion(db, invalid);
        throw SourceExcluded("source_invalid_utf8");
    }

    if (raw.empty() || std::all_of(raw.begin(), raw.end(), [](unsigned char c) { return std::isspace(c); })) {
        ArtifactEvidence empty(evidence.repository, evidence.path, evidence.commit_sha, evidence.content_sha256, "source_empty");
        MockDB db;
        assess_source_exclusion(db, empty);
        throw SourceExcluded("source_empty");
    }

    return raw;
}

std::vector<json> prepare(const json& manifest, const std::string& token, const json& transport) {
    // validate_jobs is assumed to be implemented elsewhere
    auto manager = load_manager();

    json available = transport;
    json node_ids = available["node_ids"];
    if (!node_ids.is_object()) {
        throw std::runtime_error("node identities unavailable");
    }

    std::map<std::string, bool> free = manager->node_speicherstatus();

    std::map<std::tuple<std::string, std::string, std::string, std::string, std::string>, std::vector<json>> grouped;
    for (const auto& item : manifest["jobs"]) {
        auto identity = std::make_tuple(
            item["source_repository"],
            item["source_commit"],
            item["source_path"],
            item["source_sha256"],
            item["source_language"]
        );
        grouped[identity].push_back(item);
    }

    std::vector<json> jobs;
    std::map<std::string, int> assigned;

    std::vector<std::pair<std::vector<json>, std::pair<std::string, std::optional<std::string>>>> results;
    std::vector<std::future<std::pair<std::string, std::optional<std::string>>>>
        futures;
    std::vector<std::vector<json>> groups;
    for (const auto& [_, items] : grouped) {
        groups.push_back(items);
    }

    size_t max_workers = std::min(4UL, groups.size());
    std::vector<std::thread> threads;
    std::vector<std::pair<std::vector<json>, std::pair<std::string, std::optional<std::string>>>> temp_results(groups.size());

    for (size_t i = 0; i < groups.size(); ++i) {
        threads.emplace_back([&, i]() {
            try {
                std::string text = fetch_source(groups[i][0], token, *manager);
                temp_results[i] = {groups[i], {text, std::nullopt}};
            } catch (const SourceExcluded& e) {
                temp_results[i] = {groups[i], {"", e.reason}};
            } catch (const std::exception& e) {
                temp_results[i] = {groups[i], {"", e.what()}};
            }
        });
    }

    for (auto& t : threads) {
        if (t.joinable()) t.join();
    }

    for (const auto& [items, result] : temp_results) {
        const auto& [text, error_opt] = result;
        if (error_opt.has_value()) {
            const std::string& error = *error_opt;
            for (const auto& item : items) {
                boost::uuids::uuid namespace_uuid = boost::uuids::uuid{
                    0x6f, 0x3a, 0x5c, 0x4d, 0x8e, 0x2b, 0x4a, 0x7d, 0x9c, 0x1f, 0x2e, 0x3d, 0x4c, 0x5b, 0x6a, 0x79
                }; // Placeholder for "openclaw-actions"
                std::string name = "openclaw-actions:" + manifest["run_id"].get<std::string>() + ":" +
                                   manifest["run_attempt"].get<std::string>() + ":" + item["job_id"].get<std::string>();
                boost::uuids::name_generator gen(namespace_uuid);
                boost::uuids::uuid attempt_uuid = gen(name);
                std::string attempt_id = boost::uuids::to_string(attempt_uuid);

                json job = item;
                job["attempt_id"] = attempt_id;
                job["excluded_reason"] = error;
                jobs.push_back(job);
            }
            continue;
        }

        const std::string& text = text;
        std::set<std::string> permitted = manager->zielsprachen_fuer(items[0]["source_language"], text);

        std::vector<json> eligible_items;
        for (const auto& item : items) {
            if (permitted.count(item["target_language"])) {
                eligible_items.push_back(item);
            } else {
                ArtifactEvidence evidence(item["source_repository"], item["source_path"], item["source_commit"], item["source_sha256"], "source_target_ineligible");
                MockDB db;
                assess_source_exclusion(db, evidence);

                boost::uuids::uuid namespace_uuid = boost::uuids::uuid{
                    0x6f, 0x3a, 0x5c, 0x4d, 0x8e, 0x2b, 0x4a, 0x7d, 0x9c, 0x1f, 0x2e, 0x3d, 0x4c, 0x5b, 0x6a, 0x79
                };
                std::string name = "openclaw-actions:" + manifest["run_id"].get<std::string>() + ":" +
                                   manifest["run_attempt"].get<std::string>() + ":" + item["job_id"].get<std::string>();
                boost::uuids::name_generator gen(namespace_uuid);
                boost::uuids::uuid attempt_uuid = gen(name);
                std::string attempt_id = boost::uuids::to_string(attempt_uuid);

                json job = item;
                job["attempt_id"] = attempt_id;
                job["excluded_reason"] = "source_target_ineligible";
                jobs.push_back(job);
            }
        }

        if (eligible_items.empty()) continue;

        std::vector<std::string> choices = {"node1", "node2", "node3", "node4", "node5", "node6"};
        std::vector<std::string> eligible;
        for (const auto& node : choices) {
            if (available.count(node) && available[node].get<bool>() &&
                node_ids.count(node) && node_ids[node].is_string() &&
                !node_ids[node].get<std::string>().empty() &&
                manager->node_hat_reserve(node, node_ids[node].get<std::string>(), free)) {
                eligible.push_back(node);
            }
        }

        if (eligible.empty()) {
            throw std::runtime_error("no verified node has required storage reserve");
        }

        for (const auto& item : eligible_items) {
            std::string node = *std::min_element(eligible.begin(), eligible.end(),
                [&](const std::string& a, const std::string& b) {
                    return (assigned.count(a) ? assigned[a] : 0) < (assigned.count(b) ? assigned[b] : 0);
                });
            assigned[node] = assigned.count(node) ? assigned[node] + 1 : 1;

            std::string language = item["target_language"];
            if (!manager->zielsprachen_fuer(item["source_language"], text).count(language)) {
                throw std::runtime_error("target not eligible for source");
            }

            boost::uuids::uuid namespace_uuid = boost::uuids::uuid{
                0x6f, 0x3a, 0x5c, 0x4d, 0x8e, 0x2b, 0x4a, 0x7d, 0x9c, 0x1f, 0x2e, 0x3d, 0x4c, 0x5b, 0x6a, 0x79
            };
            std::string name = "openclaw-actions:" + manifest["run_id"].get<std::string>() + ":" +
                               manifest["run_attempt"].get<std::string>() + ":" + item["job_id"].get<std::string>();
            boost::uuids::name_generator gen(namespace_uuid);
            boost::uuids::uuid attempt_uuid = gen(name);
            std::string attempt_id = boost::uuids::to_string(attempt_uuid);

            json job;
            job["job_id"] = item["job_id"];
            job["attempt_id"] = attempt_id;
            job["selected_node"] = node;
            job["selected_device_id"] = node_ids[node];
            job["source"] = item["source_path"];
            job["source_name"] = fs::path(item["source_path"]).filename().string();
            job["source_text"] = text;
            job["source_sha256"] = item["source_sha256"];
            job["source_language"] = item["source_language"];
            job["target_language"] = language;
            job["target_description"] = manager->ZIELSPRACHEN[language]["bezeichnung"];
            job["system_prompt"] = manager->system_anweisung(language);
            job["model_settings"] = {
                {"models", manager->MODELLE},
                {"attempts", 2},
                {"timeout_seconds", 60}
            };
            job["markup_hint"] = manager->markup_hinweis(item["source_language"], language);

            if (std::find(eligible.begin(), eligible.end(), node) != eligible.end() &&
                (node == "node2" || node == "node3" || node == "node4" || node == "node6")) {
                auto correction = propose(text, item["source_sha256"], item["source_language"]);
                if (!correction.empty()) {
                    for (const auto& [k, v] : correction) {
                        job[k] = v;
                    }
                }
            }

            jobs.push_back(job);
        }
    }

    return jobs;
}
