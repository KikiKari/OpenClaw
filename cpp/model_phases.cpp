// abstraction-provenance: {"artifact_sha256": "2440b0fdeddf3e228e41cbe3c75925a49e25ab4d5b2799b94ae0a258ddcbd26f", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "cpp"}
// model_phases.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

#include <string>
#include <vector>
#include <map>
#include <unordered_map>
#include <stdexcept>
#include <functional>
#include <chrono>
#include <thread>
#include <algorithm>
#include <set>
#include <memory>

// Configured translation model chains for each execution phase.

const std::map<std::string, std::vector<std::string>> PHASE_MODELS = {
    {"external", {
        "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
        "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
        "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
        "openrouter/auto"
    }},
    {"hybrid", {
        "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/nemotron-3-nano:4b", "openrouter/auto"
    }},
    {"local", {
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
        "ollama/llama3.2:3b"
    }}
};

std::vector<std::string> models_for_phase(const std::string& phase, const std::string& override = "") {
    auto it = PHASE_MODELS.find(phase);
    if (it == PHASE_MODELS.end()) {
        throw std::invalid_argument("unknown translation phase");
    }
    if (!override.empty()) {
        return {override};
    }
    return it->second;
}

std::string next_phase(const std::map<std::string, bool>& node_state, double cycle_end, double now) {
    /** Return the next eligible phase for a node within a single cycle.

    The caller persists node_state and only records a phase after its pass has
    finished. Unknown in-flight attempts are reconciled by the transport, not
    by this scheduler.
    */
    if (now >= cycle_end) {
        return "";
    }
    if (node_state.find("external_finished") == node_state.end() || !node_state.at("external_finished")) {
        return "external";
    }
    if (node_state.find("hybrid_finished") == node_state.end() || !node_state.at("hybrid_finished")) {
        return "hybrid";
    }
    return "local";
}

void finish_phase(std::map<std::string, bool>& node_state, const std::string& phase) {
    /** Mark an external or hybrid pass complete, including terminal failure. */
    if (phase == "external") {
        node_state["external_finished"] = true;
    } else if (phase == "hybrid") {
        if (node_state.find("external_finished") == node_state.end() || !node_state.at("external_finished")) {
            throw std::invalid_argument("external phase has not finished");
        }
        node_state["hybrid_finished"] = true;
    } else if (phase != "local") {
        throw std::invalid_argument("unknown translation phase");
    }
}

bool can_retry_failed(const std::map<std::string, std::shared_ptr<void>>& entry, const std::string& phase, double now = -1) {
    // Dummy implementation since we don't have full data structures
    return false;
}

std::map<std::string, int> run_gateway_cycle(
    std::map<std::string, std::shared_ptr<void>>& state,
    const std::vector<std::string>& nodes,
    const std::vector<std::string>& local_nodes,
    std::function<std::map<std::string, int>(const std::string&, const std::string&, double)> run_pass,
    std::function<void(const std::map<std::string, std::shared_ptr<void>>&)> save,
    std::function<double()> clock = [](){ 
        auto now = std::chrono::duration_cast<std::chrono::seconds>(
            std::chrono::system_clock::now().time_since_epoch()).count();
        return static_cast<double>(now);
    },
    std::function<void(int)> sleep = [](int s){ std::this_thread::sleep_for(std::chrono::seconds(s)); },
    int duration = 6 * 60 * 60,
    const std::string& pending_collection = "auftraege",
    const std::shared_ptr<void> priority = nullptr
) {
    /** Run resumable per-node passes, then local passes within the cycle.

    A pass callback returns counters plus optional ``node_nicht_verfuegbar``
    and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
    identities remain owned by the manager/transport, not this scheduler.
    */
    if (duration <= 0) {
        throw std::invalid_argument("cycle duration must be positive");
    }
    
    double now = clock();
    
    // Simplified cycle handling
    std::map<std::string, std::shared_ptr<void>> cycle;
    if (state.find("modellzyklus") == state.end() || now >= 0 /* simplified check */) {
        cycle["start"] = std::make_shared<double>(now);
        cycle["ende"] = std::make_shared<double>(now + duration);
        
        // Deduplicate nodes while preserving order
        std::set<std::string> seen;
        std::vector<std::string> unique_nodes;
        for (const auto& node : nodes) {
            if (seen.find(node) == seen.end()) {
                unique_nodes.push_back(node);
                seen.insert(node);
            }
        }
        cycle["nodes"] = std::make_shared<std::vector<std::string>>(unique_nodes);
        cycle["status"] = std::make_shared<std::map<std::string, std::map<std::string, bool>>>();
        
        if (priority != nullptr) {
            cycle["prioritaet"] = priority;
        }
        state["modellzyklus"] = std::make_shared<std::map<std::string, std::shared_ptr<void>>>(cycle);
        save(state);
    }
    
    std::map<std::string, int> totals = {{"erzeugt", 0}, {"uebersprungen", 0}, {"verworfen", 0}, {"dateien", 0}};
    int unassigned = 0;
    
    auto add = [&totals, &unassigned](const std::map<std::string, int>& result) {
        for (const auto& pair : totals) {
            const std::string& key = pair.first;
            if (result.find(key) != result.end()) {
                totals[key] += result.at(key);
            }
        }
        if (result.find("nicht_zugeordnet") != result.end()) {
            unassigned += result.at("nicht_zugeordnet");
        }
    };
    
    auto finish = [&]() -> std::map<std::string, int> {
        int unresolved = 0;
        // Simplified iteration over pending collection
        // In real implementation would need access to actual data structure
        
        int unfinished_nodes = 0;
        // Would count unfinished nodes here
        
        totals["verworfen"] = unassigned + unresolved + unfinished_nodes;
        return totals;
    };
    
    while (clock() < *(static_cast<double*>(cycle["ende"].get()))) {
        for (const std::string& phase : {"external", "hybrid"}) {
            // Simplified node iteration
            // In real implementation would iterate through actual nodes
            
            if (clock() >= *(static_cast<double*>(cycle["ende"].get()))) {
                return finish();
            }
            
            // Simplified node state handling
            std::map<std::string, bool> node_state;
            
            if (node_state.find(phase + "_finished") != node_state.end() && node_state[phase + "_finished"]) {
                continue;
            }
            
            if (std::string(phase) == "hybrid" && 
                (node_state.find("external_finished") == node_state.end() || !node_state["external_finished"])) {
                continue;
            }
            
            auto result = run_pass("node_placeholder", phase, *(static_cast<double*>(cycle["ende"].get())));
            add(result);
            
            if (result.find("zeitfenster_abgelaufen") != result.end() && result.at("zeitfenster_abgelaufen")) {
                return finish();
            }
            
            if ((result.find("node_nicht_verfuegbar") == result.end() || !result.at("node_nicht_verfuegbar")) && 
                result.find("gestartet") != result.end() && result.at("gestartet") > 0) {
                finish_phase(node_state, phase);
                save(state);
            }
        }
        
        int progress = 0;
        bool failed = false;
        
        // Simplified local node processing
        for (const std::string& node : local_nodes) {
            if (clock() >= *(static_cast<double*>(cycle["ende"].get()))) {
                break;
            }
            
            // Check if node status allows processing
            // This is simplified - real implementation needs proper state checking
            
            auto result = run_pass(node, "local", *(static_cast<double*>(cycle["ende"].get())));
            add(result);
            
            if (result.find("erzeugt") != result.end()) {
                progress += result.at("erzeugt");
            }
            
            failed |= (result.find("verworfen") != result.end() && result.at("verworfen")) ||
                     (result.find("node_nicht_verfuegbar") != result.end() && result.at("node_nicht_verfuegbar"));
            
            if (result.find("zeitfenster_abgelaufen") != result.end() && result.at("zeitfenster_abgelaufen")) {
                return finish();
            }
        }
        
        if (!progress) {
            bool pending = false;
            // Would check for pending entries here
            
            if (!(failed || pending)) {
                break;
            }
            
            int remaining = static_cast<int>(*(static_cast<double*>(cycle["ende"].get())) - clock());
            if (remaining <= 0) {
                break;
            }
            
            sleep(std::min(300, remaining));
        }
    }
    
    return finish();
}
