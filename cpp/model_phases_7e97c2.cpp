// abstraction-provenance: {"artifact_sha256": "46a7342358c655a2ac02de924b712904043873f7e81fbb3a486f6f0f2b1fc174", "source_sha256": "7e97c2943a2a98c7793d10409722083d11d54efdb0bda40c99be12efcff72f21", "target_language": "cpp"}
// model_phases.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-12 durch ABSTRACTIONS_MANAGER.py

#include <string>
#include <vector>
#include <map>
#include <any>
#include <stdexcept>
#include <chrono>
#include <functional>
#include <optional>
#include <algorithm>
#include <unordered_set>

// Helper type aliases for clarity
using String = std::string;
using StringList = std::vector<String>;
using NodeState = std::map<String, std::any>;
using PendingEntry = std::map<String, std::any>;
using PendingCollection = std::map<String, PendingEntry>;
using State = std::map<String, std::any>;
using CycleStatus = std::map<String, NodeState>;

// Predefined phase models
const std::map<String, StringList> PHASE_MODELS = {
    {"external", {
        "openrouter/deepseek/deepseek-v4.1-flash-1017",
        "openrouter/z-ai/glm-5.3",
        "openrouter/qwen/qwen3-coder-next",
        "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
        "openai/gpt-6-luna"
    }},
    {"hybrid", {
        "ollama/gemma4:12b",
        "ollama/qwen3.5:9b",
        "openai/gpt-6-luna",
        "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
        "openrouter/auto-code"
    }},
    {"local", {
        "ollama/mimo-v2.6:9b",
        "ollama/qwen3.5:9b",
        "ollama/gemma4:12b",
        "ollama/qwen3.5:4b",
        "ollama/gemma4:e4b"
    }}
};

StringList models_for_phase(const String& phase, const std::optional<String>& override = std::nullopt) {
    auto it = PHASE_MODELS.find(phase);
    if (it == PHASE_MODELS.end()) {
        throw std::invalid_argument("unknown translation phase");
    }
    if (override.has_value()) {
        return {override.value()};
    }
    return it->second;
}

String next_phase(const NodeState& node_state, double cycle_end, double now) {
    if (now >= cycle_end) {
        return "";
    }
    auto it_ext = node_state.find("external_finished");
    if (it_ext == node_state.end() || !std::any_cast<bool>(it_ext->second)) {
        return "external";
    }
    auto it_hyb = node_state.find("hybrid_finished");
    if (it_hyb == node_state.end() || !std::any_cast<bool>(it_hyb->second)) {
        return "hybrid";
    }
    return "local";
}

void finish_phase(NodeState& node_state, const String& phase) {
    if (phase == "external") {
        node_state["external_finished"] = true;
    } else if (phase == "hybrid") {
        auto it_ext = node_state.find("external_finished");
        if (it_ext == node_state.end() || !std::any_cast<bool>(it_ext->second)) {
            throw std::invalid_argument("external phase has not finished");
        }
        node_state["hybrid_finished"] = true;
    } else if (phase != "local") {
        throw std::invalid_argument("unknown translation phase");
    }
}

bool can_retry_failed(const PendingEntry& entry, const String& phase, double now = -1.0) {
    if (entry.find("status") == entry.end() || std::any_cast<String>(entry.at("status")) != "failed") {
        return false;
    }
    auto job_it = entry.find("job");
    if (job_it == entry.end() || !std::holds_alternative<std::map<String, std::any>>(job_it->second)) {
        return false;
    }
    const auto& job = std::any_cast<const std::map<String, std::any>&>(job_it->second);
    auto old_it = job.find("model_phase");
    if (old_it == job.end()) {
        return false;
    }
    String old = std::any_cast<String>(old_it->second);
    if ((old == "external" && phase == "hybrid") || (old == "hybrid" && phase == "local")) {
        return true;
    }
    auto failed_at_it = entry.find("failed_at");
    if (failed_at_it == entry.end()) {
        return false;
    }
    auto reason_it = entry.find("failure_reason");
    bool retryable_capacity = (reason_it != entry.end() && std::any_cast<String>(reason_it->second) == "worker_capacity");
    if (old != phase) {
        return false;
    }
    if (phase != "local" && !retryable_capacity) {
        return false;
    }
    if (!std::holds_alternative<double>(failed_at_it->second) && !std::holds_alternative<int>(failed_at_it->second)) {
        return false;
    }
    double failed_at = std::holds_alternative<double>(failed_at_it->second) ?
                       std::any_cast<double>(failed_at_it->second) :
                       static_cast<double>(std::any_cast<int>(failed_at_it->second));
    double current_time = (now < 0) ? std::chrono::duration<double>(std::chrono::system_clock::now().time_since_epoch()).count() : now;
    return (current_time - failed_at) >= 300.0;
}

// Callback signatures
using RunPassResult = std::map<String, int>;
using RunPassCallback = std::function<RunPassResult(const String& node, const String& phase, double cycle_end)>;
using SaveCallback = std::function<void(const State&)>;

RunPassResult run_gateway_cycle(
    State& state,
    const StringList& nodes,
    const StringList& local_nodes,
    const RunPassCallback& run_pass,
    const SaveCallback& save,
    std::function<double()> clock = []() { return std::chrono::duration<double>(std::chrono::system_clock::now().time_since_epoch()).count(); },
    std::function<void(double)> sleep = [](double seconds) { std::this_thread::sleep_for(std::chrono::duration<double>(seconds)); },
    double duration = 6 * 60 * 60,
    const String& pending_collection = "auftraege",
    const std::optional<String>& priority = std::nullopt
) {
    if (duration <= 0) {
        throw std::invalid_argument("cycle duration must be positive");
    }
    double now = clock();
    auto cycle_it = state.find("modellzyklus");
    if (cycle_it == state.end() || !std::holds_alternative<std::map<String, std::any>>(cycle_it->second) ||
        now >= std::any_cast<std::map<String, std::any>&>(cycle_it->second).get("ende", 0.0)) {
        std::map<String, std::any> cycle;
        cycle["start"] = now;
        cycle["ende"] = now + duration;
        std::unordered_set<String> unique_nodes(nodes.begin(), nodes.end());
        cycle["nodes"] = StringList(unique_nodes.begin(), unique_nodes.end());
        cycle["status"] = CycleStatus{};
        if (priority.has_value()) {
            cycle["prioritaet"] = priority.value();
        }
        state["modellzyklus"] = cycle;
        save(state);
    }
    auto& cycle = std::any_cast<std::map<String, std::any>&>(state.at("modellzyklus"));
    auto& cycle_nodes = std::any_cast<StringList&>(cycle.at("nodes"));
    auto& cycle_status = std::any_cast<CycleStatus&>(cycle.at("status"));

    RunPassResult totals{{"erzeugt", 0}, {"uebersprungen", 0}, {"verworfen", 0}, {"dateien", 0}};
    int unassigned = 0;

    auto add = [&](const RunPassResult& result) {
        for (const auto& kv : totals) {
            auto it = result.find(kv.first);
            if (it != result.end()) {
                totals[kv.first] += it->second;
            }
        }
        auto it_unassigned = result.find("nicht_zugeordnet");
        if (it_unassigned != result.end()) {
            unassigned += it_unassigned->second;
        }
    };

    auto finish = [&]() -> RunPassResult {
        int unresolved = 0;
        auto pending_it = state.find(pending_collection);
        if (pending_it != state.end() && std::holds_alternative<PendingCollection>(pending_it->second)) {
            const auto& pending = std::any_cast<const PendingCollection&>(pending_it->second);
            for (const auto& entry : pending) {
                const auto& e = entry.second;
                if (e.find("job") == e.end() || !std::holds_alternative<std::map<String, std::any>>(e.at("job"))) {
                    continue;
                }
                const auto& job = std::any_cast<const std::map<String, std::any>&>(e.at("job"));
                if (job.find("model_cycle") == job.end() ||
                    std::any_cast<double>(job.at("model_cycle")) != std::any_cast<double>(cycle.at("start"))) {
                    continue;
                }
                if (e.find("status") != e.end() && std::any_cast<String>(e.at("status")) == "completed" &&
                    e.find("accepted") != e.end() && std::any_cast<bool>(e.at("accepted"))) {
                    continue;
                }
                unresolved++;
            }
        }
        int unfinished_nodes = 0;
        for (const auto& node : cycle_nodes) {
            auto node_status_it = cycle_status.find(node);
            if (node_status_it == cycle_status.end()) {
                unfinished_nodes++;
                continue;
            }
            bool all_phases_done = true;
            for (const auto& phase : {"external", "hybrid"}) {
                String key = phase + "_finished";
                auto phase_it = node_status_it->second.find(key);
                if (phase_it == node_status_it->second.end() || !std::any_cast<bool>(phase_it->second)) {
                    all_phases_done = false;
                    break;
                }
            }
            if (!all_phases_done) {
                unfinished_nodes++;
            }
        }
        totals["verworfen"] = unassigned + unresolved + unfinished_nodes;
        return totals;
    };

    while (clock() < std::any_cast<double>(cycle.at("ende"))) {
        for (const auto& phase : {"external", "hybrid"}) {
            for (const auto& node : cycle_nodes) {
                if (clock() >= std::any_cast<double>(cycle.at("ende"))) {
                    return finish();
                }
                auto& node_state = cycle_status[node];
                String finished_key = phase + "_finished";
                if (node_state.find(finished_key) != node_state.end() &&
                    std::any_cast<bool>(node_state[finished_key])) {
                    continue;
                }
                if (phase == "hybrid" && (node_state.find("external_finished") == node_state.end() ||
                                          !std::any_cast<bool>(node_state["external_finished"]))) {
                    continue;
                }
                RunPassResult result = run_pass(node, phase, std::any_cast<double>(cycle.at("ende")));
                add(result);
                if (result.find("zeitfenster_abgelaufen") != result.end() && result.at("zeitfenster_abgelaufen") != 0) {
                    return finish();
                }
                if (result.find("node_nicht_verfuegbar") == result.end() || result.at("node_nicht_verfuegbar") == 0) {
                    if (result.find("gestartet") == result.end() || result.at("gestartet") > 0) {
                        finish_phase(node_state, phase);
                        save(state);
                    }
                }
            }
        }

        int progress = 0;
        bool failed = false;
        for (const auto& node : cycle_nodes) {
            if (clock() >= std::any_cast<double>(cycle.at("ende"))) {
                break;
            }
            if (std::find(local_nodes.begin(), local_nodes.end(), node) == local_nodes.end()) {
                continue;
            }
            auto& node_state = cycle_status[node];
            if (node_state.find("hybrid_finished") == node_state.end() ||
                !std::any_cast<bool>(node_state["hybrid_finished"])) {
                continue;
            }
            RunPassResult result = run_pass(node, "local", std::any_cast<double>(cycle.at("ende")));
            add(result);
            auto it_erzeugt = result.find("erzeugt");
            progress += (it_erzeugt != result.end()) ? it_erzeugt->second : 0;
            auto it_verworfen = result.find("verworfen");
            auto it_node_nicht = result.find("node_nicht_verfuegbar");
            failed |= ((it_verworfen != result.end() && it_verworfen->second != 0) ||
                       (it_node_nicht != result.end() && it_node_nicht->second != 0));
            if (result.find("zeitfenster_abgelaufen") != result.end() && result.at("zeitfenster_abgelaufen") != 0) {
                return finish();
            }
        }

        if (progress == 0) {
            bool pending = false;
            auto pending_it = state.find(pending_collection);
            if (pending_it != state.end() && std::holds_alternative<PendingCollection>(pending_it->second)) {
                const auto& pending_map = std::any_cast<const PendingCollection&>(pending_it->second);
                for (const auto& entry : pending_map) {
                    const auto& e = entry.second;
                    if (e.find("status") == e.end() || std::any_cast<String>(e.at("status")) != "failed") {
                        continue;
                    }
                    if (e.find("job") == e.end() || !std::holds_alternative<std::map<String, std::any>>(e.at("job"))) {
                        continue;
                    }
                    const auto& job = std::any_cast<const std::map<String, std::any>&>(e.at("job"));
                    if (job.find("model_phase") == job.end()) {
                        continue;
                    }
                    String phase = std::any_cast<String>(job.at("model_phase"));
                    if (std::find({"external", "hybrid", "local"}, phase) == std::end({"external", "hybrid", "local"})) {
                        continue;
                    }
                    if (e.find("failed_at") == e.end() ||
                        (!std::holds_alternative<double>(e.at("failed_at")) && !std::holds_alternative<int>(e.at("failed_at")))) {
                        continue;
                    }
                    double failed_at = std::holds_alternative<double>(e.at("failed_at")) ?
                                       std::any_cast<double>(e.at("failed_at")) :
                                       static_cast<double>(std::any_cast<int>(e.at("failed_at")));
                    if (failed_at < std::any_cast<double>(cycle.at("start"))) {
                        continue;
                    }
                    pending = true;
                    break;
                }
            }
            if (!failed && !pending) {
                break;
            }
            double remaining = std::any_cast<double>(cycle.at("ende")) - clock();
            if (remaining <= 0) {
                break;
            }
            sleep(std::min(300.0, remaining));
        }
    }
    return finish();
}
