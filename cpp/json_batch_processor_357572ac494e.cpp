// abstraction-provenance: {"artifact_sha256": "860c1070d4fb3cd6a607b266df0fc45bd235be22ee100b29a7d8d61b2aacd014", "source_sha256": "40b902ee3739509c4b2ef72ed57b4d983e5b509f6e446d20ab14d630d9773322", "target_language": "cpp"}
// json_batch_processor.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_batch_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_batch_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <vector>
#include <string>
#include <filesystem>
#include <thread>
#include <future>
#include <queue>
#include <mutex>
#include <condition_variable>
#include <algorithm>
#include <sstream>
#include <exception>
#include <optional>
#include <map>
#include <set>
#include <chrono>

// Forward declarations
class JSONProcessingError;
class BatchResult;
std::vector<BatchResult> process_file_batch(const std::vector<std::filesystem::path>& file_paths, bool repair, int max_workers);
std::vector<BatchResult> process_jsonl_file(const std::filesystem::path& file_path, bool repair);
void write_jsonl(const std::vector<BatchResult>& results, const std::filesystem::path& output_path, bool only_successful);

/**
 * @brief Custom exception for JSON processing errors
 */
class JSONProcessingError : public std::exception {
private:
    std::string message;

public:
    explicit JSONProcessingError(const std::string& msg) : message(msg) {}

    const char* what() const noexcept override {
        return message.c_str();
    }
};

/**
 * @brief Result of a batch processing operation
 */
class BatchResult {
public:
    int index;
    std::string source;
    bool success;
    std::string data; // In C++, we'll store JSON as string
    std::string error;

    BatchResult(int idx, const std::string& src, bool succ, 
                const std::string& d = "", const std::string& err = "")
        : index(idx), source(src), success(succ), data(d), error(err) {}
};

/**
 * @brief Simple JSON parser/validator stub
 * In a real implementation, you would use a proper JSON library like nlohmann/json
 */
std::string parse_json(const std::string& content, bool repair = true) {
    // This is a placeholder - in reality, you'd use a JSON library
    // For now, we just return the content as-is if it's valid JSON-like
    if (content.empty()) {
        throw JSONProcessingError("Empty content");
    }
    
    // Basic validation check
    if (content[0] != '{' && content[0] != '[') {
        if (repair) {
            // Attempt basic repair by wrapping in object
            return "{\"repaired\": " + content + "}";
        } else {
            throw JSONProcessingError("Invalid JSON format");
        }
    }
    
    return content;
}

/**
 * @brief Reads JSON-Lines (NDJSON) file line by line
 * 
 * @param file_path Path to .jsonl or .ndjson file
 * @return Vector of parsed JSON strings
 */
std::vector<std::string> read_jsonl(const std::filesystem::path& file_path) {
    std::vector<std::string> lines;
    std::ifstream file(file_path);
    
    if (!file.is_open()) {
        throw std::runtime_error("Cannot open file: " + file_path.string());
    }
    
    std::string line;
    int line_num = 0;
    
    while (std::getline(file, line)) {
        line_num++;
        // Trim whitespace
        line.erase(0, line.find_first_not_of(" \t\r\n"));
        line.erase(line.find_last_not_of(" \t\r\n") + 1);
        
        if (!line.empty()) {
            lines.push_back(line);
        }
    }
    
    return lines;
}

/**
 * @brief Processes a batch of inputs in parallel
 * 
 * @param inputs List of inputs to process
 * @param processor Function that takes (input, index) and returns BatchResult
 * @param max_workers Number of parallel workers
 * @return Vector of BatchResult objects
 */
template<typename ProcessorFunc>
std::vector<BatchResult> process_batch(
    const std::vector<std::string>& inputs,
    ProcessorFunc processor,
    int max_workers = 4
) {
    std::vector<std::future<BatchResult>> futures;
    std::vector<BatchResult> results;
    
    // Launch tasks
    for (size_t i = 0; i < inputs.size(); ++i) {
        futures.push_back(std::async(std::launch::async, processor, inputs[i], static_cast<int>(i)));
    }
    
    // Collect results
    for (auto& future : futures) {
        try {
            results.push_back(future.get());
        } catch (const std::exception& e) {
            // Handle unexpected exceptions
            results.emplace_back(0, "unknown", false, "", "Unexpected error: " + std::string(e.what()));
        }
    }
    
    // Sort by index
    std::sort(results.begin(), results.end(), [](const BatchResult& a, const BatchResult& b) {
        return a.index < b.index;
    });
    
    return results;
}

/**
 * @brief Processes multiple JSON files in batch
 * 
 * @param file_paths List of file paths
 * @param repair Whether to apply JSON repair
 * @param max_workers Parallel workers
 * @return Vector of BatchResult objects
 */
std::vector<BatchResult> process_file_batch(
    const std::vector<std::filesystem::path>& file_paths,
    bool repair,
    int max_workers
) {
    auto processor = [repair](const std::filesystem::path& path, int idx) -> BatchResult {
        try {
            std::ifstream file(path);
            if (!file.is_open()) {
                throw JSONProcessingError("Cannot open file: " + path.string());
            }
            
            std::stringstream buffer;
            buffer << file.rdbuf();
            std::string content = buffer.str();
            
            std::string data = parse_json(content, repair);
            
            return BatchResult(idx, path.string(), true, data);
        } catch (const JSONProcessingError& e) {
            return BatchResult(idx, path.string(), false, "", e.what());
        } catch (const std::exception& e) {
            return BatchResult(idx, path.string(), false, "", std::string(typeid(e).name()) + ": " + e.what());
        }
    };
    
    std::vector<std::string> paths_str;
    for (const auto& path : file_paths) {
        paths_str.push_back(path.string());
    }
    
    // Convert paths to strings for the generic process_batch function
    return process_batch(paths_str, [processor, &file_paths](const std::string& path_str, int idx) {
        return processor(std::filesystem::path(path_str), idx);
    }, max_workers);
}

/**
 * @brief Processes a JSON-Lines file
 * 
 * @param file_path Path to .jsonl file
 * @param repair Whether to apply repair
 * @return Vector of BatchResult objects
 */
std::vector<BatchResult> process_jsonl_file(
    const std::filesystem::path& file_path,
    bool repair
) {
    std::vector<BatchResult> results;
    
    std::ifstream file(file_path);
    if (!file.is_open()) {
        throw std::runtime_error("Cannot open file: " + file_path.string());
    }
    
    std::string line;
    int line_num = 0;
    
    while (std::getline(file, line)) {
        line_num++;
        // Trim whitespace
        line.erase(0, line.find_first_not_of(" \t\r\n"));
        line.erase(line.find_last_not_of(" \t\r\n") + 1);
        
        if (line.empty()) {
            continue;
        }
        
        try {
            std::string data = parse_json(line, repair);
            results.emplace_back(line_num, file_path.string() + ":" + std::to_string(line_num), true, data);
        } catch (const JSONProcessingError& e) {
            results.emplace_back(line_num, file_path.string() + ":" + std::to_string(line_num), false, "", e.what());
        }
    }
    
    return results;
}

/**
 * @brief Writes BatchResult list as JSON-Lines
 * 
 * @param results List of results
 * @param output_path Output file
 * @param only_successful Only write successful results
 */
void write_jsonl(const std::vector<BatchResult>& results, const std::filesystem::path& output_path, bool only_successful) {
    std::ofstream file(output_path);
    if (!file.is_open()) {
        throw std::runtime_error("Cannot open output file: " + output_path.string());
    }
    
    for (const auto& result : results) {
        if (only_successful && !result.success) {
            continue;
        }
        
        // Simple JSON serialization for BatchResult
        file << "{"
             << "\"index\":" << result.index << ","
             << "\"source\":\"" << result.source << "\","
             << "\"success\":" << (result.success ? "true" : "false") << ","
             << "\"data\":\"" << result.data << "\","
             << "\"error\":\"" << result.error << "\""
             << "}\n";
    }
}

/**
 * @brief Command line argument parser
 */
class ArgParser {
public:
    struct Arguments {
        std::vector<std::string> inputs;
        bool jsonl = false;
        bool repair = true;
        int workers = 4;
        std::optional<std::string> output;
        bool summary = false;
    };
    
    static Arguments parse(int argc, char* argv[]) {
        Arguments args;
        
        if (argc < 2) {
            print_help();
            exit(1);
        }
        
        for (int i = 1; i < argc; ++i) {
            std::string arg = argv[i];
            
            if (arg == "--jsonl" || arg == "-l") {
                args.jsonl = true;
            } else if (arg == "--repair" || arg == "-r") {
                args.repair = true;
            } else if (arg == "--no-repair") {
                args.repair = false;
            } else if (arg == "--workers" || arg == "-w") {
                if (i + 1 < argc) {
                    args.workers = std::stoi(argv[++i]);
                }
            } else if (arg == "--output" || arg == "-o") {
                if (i + 1 < argc) {
                    args.output = argv[++i];
                }
            } else if (arg == "--summary" || arg == "-s") {
                args.summary = true;
            } else if (arg == "--help" || arg == "-h") {
                print_help();
                exit(0);
            } else if (arg[0] != '-') {
                args.inputs.push_back(arg);
            } else {
                std::cerr << "Unknown argument: " << arg << std::endl;
                exit(1);
            }
        }
        
        if (args.inputs.empty()) {
            std::cerr << "No input files specified." << std::endl;
            exit(1);
        }
        
        return args;
    }

private:
    static void print_help() {
        std::cout << "Batch JSON Processor - Verarbeitet mehrere JSON-Dateien oder JSON-Lines (NDJSON).\n"
                  << "Usage: json_batch_processor [options] <input_files>\n"
                  << "\nOptions:\n"
                  << "  --jsonl, -l           Treat inputs as JSON-Lines files\n"
                  << "  --repair, -r          Enable JSON repair (default)\n"
                  << "  --no-repair           Disable JSON repair\n"
                  << "  --workers, -w N       Parallel workers (default: 4)\n"
                  << "  --output, -o FILE     Output JSON-Lines file\n"
                  << "  --summary, -s         Show summary only\n"
                  << "  --help, -h            Show this help\n";
    }
};

/**
 * @brief Main function
 */
int main(int argc, char* argv[]) {
    try {
        auto args = ArgParser::parse(argc, argv);
        
        std::vector<BatchResult> all_results;
        
        if (args.jsonl) {
            // JSON-Lines mode
            for (const auto& input_path : args.inputs) {
                auto results = process_jsonl_file(input_path, args.repair);
                all_results.insert(all_results.end(), results.begin(), results.end());
            }
        } else {
            // Standard JSON batch
            std::vector<std::filesystem::path> file_paths;
            for (const auto& input : args.inputs) {
                file_paths.emplace_back(input);
            }
            all_results = process_file_batch(file_paths, args.repair, args.workers);
        }
        
        // Output
        int successful = 0;
        int failed = 0;
        
        for (const auto& result : all_results) {
            if (result.success) {
                successful++;
                if (!args.summary) {
                    std::cout << result.data << std::endl;
                }
            } else {
                failed++;
                if (!args.summary) {
                    std::cerr << "ERROR [" << result.source << "]: " << result.error << std::endl;
                }
            }
        }
        
        if (args.summary) {
            std::cout << "Processed: " << all_results.size() << std::endl;
            std::cout << "Successful: " << successful << std::endl;
            std::cout << "Failed: " << failed << std::endl;
        }
        
        // Optional: JSONL output
        if (args.output.has_value()) {
            write_jsonl(all_results, args.output.value(), false);
            std::cerr << "\nResults written to: " << args.output.value() << std::endl;
        }
        
        return (failed == 0) ? 0 : 1;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
}
