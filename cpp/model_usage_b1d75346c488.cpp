// abstraction-provenance: {"artifact_sha256": "135192658bd69ff18a548a03511c8ee1426d18df4d5568e11a5d0908f8483ea0", "source_sha256": "502dcda47466a4ab74da59badbe4b12c4782ed031c43d5038f8bd8534373cd35", "target_language": "cpp"}
// model_usage.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/model-usage/scripts/model_usage.py
// auch in: OpenClaw@gateway2:skills/model-usage/scripts/model_usage.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <optional>
#include <fstream>
#include <sstream>
#include <stdexcept>
#include <algorithm>
#include <cstdlib>
#include <cstdio>
#include <memory>
#include <chrono>
#include <iomanip>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

void eprint(const std::string& msg) {
    std::cerr << msg << std::endl;
}

std::string exec_command(const std::vector<std::string>& cmd) {
    std::string command_str;
    for (size_t i = 0; i < cmd.size(); ++i) {
        if (i > 0) command_str += " ";
        command_str += cmd[i];
    }

    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(command_str.c_str(), "r"), pclose);
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }

    std::string result;
    char buffer[128];
    while (fgets(buffer, sizeof buffer, pipe.get()) != nullptr) {
        result += buffer;
    }
    return result;
}

std::vector<json> run_codexbar_cost(const std::string& provider) {
    std::vector<std::string> cmd = {"codexbar", "cost", "--format", "json", "--provider", provider};
    try {
        std::string output = exec_command(cmd);
        json payload = json::parse(output);
        if (!payload.is_array()) {
            throw std::runtime_error("Expected codexbar cost JSON array.");
        }
        return payload;
    } catch (const std::exception&) {
        throw std::runtime_error("codexbar not found on PATH. Install CodexBar CLI first.");
    } catch (...) {
        throw std::runtime_error("codexbar cost failed.");
    }
}

json load_payload(const std::optional<std::string>& input_path, const std::string& provider) {
    json data;
    if (input_path.has_value()) {
        std::string raw;
        if (input_path.value() == "-") {
            std::stringstream buffer;
            buffer << std::cin.rdbuf();
            raw = buffer.str();
        } else {
            std::ifstream file(input_path.value());
            std::stringstream buffer;
            buffer << file.rdbuf();
            raw = buffer.str();
        }
        data = json::parse(raw);
    } else {
        auto list_data = run_codexbar_cost(provider);
        for (const auto& entry : list_data) {
            if (entry.contains("provider") && entry["provider"] == provider) {
                return entry;
            }
        }
        throw std::runtime_error("Provider '" + provider + "' not found in codexbar payload.");
    }

    if (data.is_object()) {
        return data;
    }

    if (data.is_array()) {
        for (const auto& entry : data) {
            if (entry.is_object() && entry.contains("provider") && entry["provider"] == provider) {
                return entry;
            }
        }
        throw std::runtime_error("Provider '" + provider + "' not found in codexbar payload.");
    }

    throw std::runtime_error("Unsupported JSON input format.");
}

std::vector<json> parse_daily_entries(const json& payload) {
    std::vector<json> result;
    if (payload.contains("daily") && payload["daily"].is_array()) {
        for (const auto& entry : payload["daily"]) {
            if (entry.is_object()) {
                result.push_back(entry);
            }
        }
    }
    return result;
}

std::optional<std::chrono::year_month_day> parse_date(const std::string& value) {
    try {
        std::tm tm = {};
        std::istringstream ss(value);
        ss >> std::get_time(&tm, "%Y-%m-%d");
        if (ss.fail()) {
            return std::nullopt;
        }
        return std::chrono::year_month_day{
            std::chrono::year(tm.tm_year + 1900),
            std::chrono::month(tm.tm_mon + 1),
            std::chrono::day(tm.tm_mday)
        };
    } catch (...) {
        return std::nullopt;
    }
}

std::vector<json> filter_by_days(const std::vector<json>& entries, const std::optional<int>& days) {
    if (!days.has_value()) {
        return entries;
    }

    auto today = std::chrono::floor<std::chrono::days>(std::chrono::system_clock::now());
    auto cutoff_date = today - std::chrono::days(*days - 1);

    std::vector<json> filtered;
    for (const auto& entry : entries) {
        if (entry.contains("date") && entry["date"].is_string()) {
            auto date_opt = parse_date(entry["date"]);
            if (date_opt.has_value()) {
                auto ymd = *date_opt;
                auto sys_days = std::chrono::sys_days(ymd);
                if (sys_days >= cutoff_date) {
                    filtered.push_back(entry);
                }
            }
        }
    }
    return filtered;
}

std::map<std::string, double> aggregate_costs(const std::vector<json>& entries) {
    std::map<std::string, double> totals;
    for (const auto& entry : entries) {
        if (entry.contains("modelBreakdowns") && entry["modelBreakdowns"].is_array()) {
            for (const auto& item : entry["modelBreakdowns"]) {
                if (item.is_object() && 
                    item.contains("modelName") && item["modelName"].is_string() &&
                    item.contains("cost") && item["cost"].is_number()) {
                    std::string model = item["modelName"];
                    double cost = item["cost"];
                    totals[model] += cost;
                }
            }
        }
    }
    return totals;
}

std::pair<std::optional<std::string>, std::optional<std::string>> pick_current_model(const std::vector<json>& entries) {
    if (entries.empty()) {
        return {std::nullopt, std::nullopt};
    }

    std::vector<json> sorted_entries = entries;
    std::sort(sorted_entries.begin(), sorted_entries.end(), [](const json& a, const json& b) {
        std::string date_a = a.contains("date") && a["date"].is_string() ? a["date"] : "";
        std::string date_b = b.contains("date") && b["date"].is_string() ? b["date"] : "";
        return date_a < date_b;
    });

    for (auto it = sorted_entries.rbegin(); it != sorted_entries.rend(); ++it) {
        const auto& entry = *it;
        if (entry.contains("modelBreakdowns") && entry["modelBreakdowns"].is_array() && !entry["modelBreakdowns"].empty()) {
            std::vector<std::pair<std::string, double>> scored;
            for (const auto& item : entry["modelBreakdowns"]) {
                if (item.is_object() && 
                    item.contains("modelName") && item["modelName"].is_string() &&
                    item.contains("cost") && item["cost"].is_number()) {
                    scored.emplace_back(item["modelName"], static_cast<double>(item["cost"]));
                }
            }
            if (!scored.empty()) {
                std::sort(scored.begin(), scored.end(), [](const auto& a, const auto& b) {
                    return a.second > b.second;
                });
                std::string latest_date;
                if (entry.contains("date") && entry["date"].is_string()) {
                    latest_date = entry["date"];
                }
                return {scored[0].first, latest_date};
            }
        }
        if (entry.contains("modelsUsed") && entry["modelsUsed"].is_array() && !entry["modelsUsed"].empty()) {
            const auto& models_used = entry["modelsUsed"];
            if (models_used.back().is_string()) {
                std::string latest_date;
                if (entry.contains("date") && entry["date"].is_string()) {
                    latest_date = entry["date"];
                }
                return {models_used.back(), latest_date};
            }
        }
    }
    return {std::nullopt, std::nullopt};
}

std::string usd(const std::optional<double>& value) {
    if (!value.has_value()) {
        return "—";
    }
    std::ostringstream oss;
    oss << std::fixed << std::setprecision(2) << *value;
    return "$" + oss.str();
}

std::pair<std::optional<std::string>, std::optional<double>> latest_day_cost(const std::vector<json>& entries, const std::string& model) {
    if (entries.empty()) {
        return {std::nullopt, std::nullopt};
    }

    std::vector<json> sorted_entries = entries;
    std::sort(sorted_entries.begin(), sorted_entries.end(), [](const json& a, const json& b) {
        std::string date_a = a.contains("date") && a["date"].is_string() ? a["date"] : "";
        std::string date_b = b.contains("date") && b["date"].is_string() ? b["date"] : "";
        return date_a < date_b;
    });

    for (auto it = sorted_entries.rbegin(); it != sorted_entries.rend(); ++it) {
        const auto& entry = *it;
        if (entry.contains("modelBreakdowns") && entry["modelBreakdowns"].is_array()) {
            for (const auto& item : entry["modelBreakdowns"]) {
                if (item.is_object() && item.contains("modelName") && item["modelName"].is_string() &&
                    item["modelName"] == model) {
                    std::optional<std::string> day;
                    if (entry.contains("date") && entry["date"].is_string()) {
                        day = entry["date"];
                    }
                    std::optional<double> cost;
                    if (item.contains("cost") && item["cost"].is_number()) {
                        cost = item["cost"];
                    }
                    return {day, cost};
                }
            }
        }
    }
    return {std::nullopt, std::nullopt};
}

std::string render_text_current(
    const std::string& provider,
    const std::string& model,
    const std::optional<std::string>& latest_date,
    const std::optional<double>& total_cost,
    const std::optional<double>& latest_cost,
    const std::optional<std::string>& latest_cost_date,
    int entry_count
) {
    std::vector<std::string> lines = {
        "Provider: " + provider,
        "Current model: " + model
    };
    
    if (latest_date.has_value()) {
        lines.push_back("Latest model date: " + *latest_date);
    }
    lines.push_back("Total cost (rows): " + usd(total_cost));
    if (latest_cost_date.has_value()) {
        lines.push_back("Latest day cost: " + usd(latest_cost) + " (" + *latest_cost_date + ")");
    }
    lines.push_back("Daily rows: " + std::to_string(entry_count));
    
    std::string result;
    for (size_t i = 0; i < lines.size(); ++i) {
        if (i > 0) result += "\n";
        result += lines[i];
    }
    return result;
}

std::string render_text_all(const std::string& provider, const std::map<std::string, double>& totals) {
    std::vector<std::string> lines = {
        "Provider: " + provider,
        "Models:"
    };
    
    std::vector<std::pair<std::string, double>> sorted_totals(totals.begin(), totals.end());
    std::sort(sorted_totals.begin(), sorted_totals.end(), [](const auto& a, const auto& b) {
        return a.second > b.second;
    });
    
    for (const auto& pair : sorted_totals) {
        lines.push_back("- " + pair.first + ": " + usd(pair.second));
    }
    
    std::string result;
    for (size_t i = 0; i < lines.size(); ++i) {
        if (i > 0) result += "\n";
        result += lines[i];
    }
    return result;
}

json build_json_current(
    const std::string& provider,
    const std::string& model,
    const std::optional<std::string>& latest_date,
    const std::optional<double>& total_cost,
    const std::optional<double>& latest_cost,
    const std::optional<std::string>& latest_cost_date,
    int entry_count
) {
    json j;
    j["provider"] = provider;
    j["mode"] = "current";
    j["model"] = model;
    j["latestModelDate"] = latest_date.value_or(nullptr);
    j["totalCostUSD"] = total_cost.value_or(nullptr);
    j["latestDayCostUSD"] = latest_cost.value_or(nullptr);
    j["latestDayCostDate"] = latest_cost_date.value_or(nullptr);
    j["dailyRowCount"] = entry_count;
    return j;
}

json build_json_all(const std::string& provider, const std::map<std::string, double>& totals) {
    json j;
    j["provider"] = provider;
    j["mode"] = "all";
    
    std::vector<json> models;
    std::vector<std::pair<std::string, double>> sorted_totals(totals.begin(), totals.end());
    std::sort(sorted_totals.begin(), sorted_totals.end(), [](const auto& a, const auto& b) {
        return a.second > b.second;
    });
    
    for (const auto& pair : sorted_totals) {
        json model_entry;
        model_entry["model"] = pair.first;
        model_entry["totalCostUSD"] = pair.second;
        models.push_back(model_entry);
    }
    j["models"] = models;
    return j;
}

int main(int argc, char* argv[]) {
    std::string provider = "codex";
    std::string mode = "current";
    std::optional<std::string> model;
    std::optional<std::string> input;
    std::optional<int> days;
    std::string format = "text";
    bool pretty = false;
    
    // Simple argument parsing (in a real application, use a proper library like CLI11)
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--provider" && i + 1 < argc) {
            provider = argv[++i];
        } else if (arg == "--mode" && i + 1 < argc) {
            mode = argv[++i];
        } else if (arg == "--model" && i + 1 < argc) {
            model = argv[++i];
        } else if (arg == "--input" && i + 1 < argc) {
            input = argv[++i];
        } else if (arg == "--days" && i + 1 < argc) {
            days = std::stoi(argv[++i]);
        } else if (arg == "--format" && i + 1 < argc) {
            format = argv[++i];
        } else if (arg == "--pretty") {
            pretty = true;
        }
    }
    
    try {
        json payload = load_payload(input, provider);
        std::vector<json> entries = parse_daily_entries(payload);
        entries = filter_by_days(entries, days);
        
        if (mode == "current") {
            std::string model_name;
            std::optional<std::string> latest_date;
            
            if (model.has_value()) {
                model_name = *model;
            } else {
                auto result = pick_current_model(entries);
                if (!result.first.has_value()) {
                    eprint("No model data found in codexbar cost payload.");
                    return 2;
                }
                model_name = *result.first;
                latest_date = result.second;
            }
            
            auto totals = aggregate_costs(entries);
            std::optional<double> total_cost;
            if (totals.find(model_name) != totals.end()) {
                total_cost = totals[model_name];
            }
            
            auto latest_result = latest_day_cost(entries, model_name);
            auto latest_cost_date = latest_result.first;
            auto latest_cost = latest_result.second;
            
            if (format == "json") {
                json payload_out = build_json_current(
                    provider,
                    model_name,
                    latest_date,
                    total_cost,
                    latest_cost,
                    latest_cost_date,
                    static_cast<int>(entries.size())
                );
                if (pretty) {
                    std::cout << payload_out.dump(2) << std::endl;
                } else {
                    std::cout << payload_out.dump() << std::endl;
                }
            } else {
                std::cout << render_text_current(
                    provider,
                    model_name,
                    latest_date,
                    total_cost,
                    latest_cost,
                    latest_cost_date,
                    static_cast<int>(entries.size())
                ) << std::endl;
            }
            return 0;
        }
        
        auto totals = aggregate_costs(entries);
        if (totals.empty()) {
            eprint("No model breakdowns found in codexbar cost payload.");
            return 2;
        }
        
        if (format == "json") {
            json payload_out = build_json_all(provider, totals);
            if (pretty) {
                std::cout << payload_out.dump(2) << std::endl;
            } else {
                std::cout << payload_out.dump() << std::endl;
            }
        } else {
            std::cout << render_text_all(provider, totals) << std::endl;
        }
        return 0;
    } catch (const std::exception& e) {
        eprint(e.what());
        return 1;
    }
}
