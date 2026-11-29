// abstraction-provenance: {"artifact_sha256": "f9be61b5165e22b6741cdb4ba7c5073221f21383a1ee59d02df244d87f6133fd", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "cpp"}
// translation_worker.py — portiert nach cpp
// Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <stdexcept>
#include <fstream>
#include <sstream>
#include <cstdlib>
#include <cstring>
#include <thread>
#include <chrono>
#include <curl/curl.h>
#include <json/json.h>

// Konfigurationen
const std::string API_URL = "https://openrouter.ai/api/v1/chat/completions";
const std::vector<std::string> MODELS = {
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct"
};
const int ATTEMPTS = 3;
const int MODEL_TIMEOUT = 240;
const size_t MAX_REQUEST_BYTES = 1024 * 1024; // 1 MB
const size_t MAX_RESPONSE_BYTES = 1024 * 1024; // 1 MB

// Globale Variablen für Transport
const std::vector<std::string> IDENTITY = {"id", "source_name", "source_language", "target_description"};
const std::vector<std::string> INPUTS = {"system_prompt", "source_text"};

// Struktur zur Speicherung der Antwortdaten von cURL
struct CurlResponse {
    std::string data;
    long http_code;
};

// Callback-Funktion zum Schreiben der cURL-Antwort
size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    size_t total_size = size * nmemb;
    userp->append((char*)contents, total_size);
    return total_size;
}

// Funktion zum Senden einer HTTP-Anfrage mit cURL
CurlResponse send_request(const std::string& url, const std::string& post_data, const std::string& api_key, int timeout) {
    CURL* curl;
    CURLcode res;
    CurlResponse response;
    response.http_code = 0;

    curl = curl_easy_init();
    if(curl) {
        struct curl_slist* headers = nullptr;
        std::string header_auth = "Authorization: Bearer " + api_key;
        headers = curl_slist_append(headers, header_auth.c_str());
        headers = curl_slist_append(headers, "Content-Type: application/json");
        headers = curl_slist_append(headers, "HTTP-Referer: https://github.com/KikiKari/Projects");
        headers = curl_slist_append(headers, "X-Title: Abstractions Manager");

        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_POSTFIELDS, post_data.c_str());
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response.data);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeout);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);

        res = curl_easy_perform(curl);
        if(res == CURLE_OK) {
            curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response.http_code);
        }

        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
    }
    return response;
}

// Hilfsfunktion zur Überprüfung, ob ein String leer oder nur Whitespace ist
bool is_empty_or_whitespace(const std::string& str) {
    return str.find_first_not_of(" \t\n\r\f\v") == std::string::npos;
}

// Hauptübersetzungsfunktion
Json::Value translate(const Json::Value& job, const std::string& node, const std::string& api_key) {
    // Validierung des Jobs
    if(!job.isObject()) {
        throw std::invalid_argument("invalid job");
    }
    for(const auto& key : IDENTITY) {
        if(!job.isMember(key) || !job[key].isString() || is_empty_or_whitespace(job[key].asString())) {
            throw std::invalid_argument("invalid job");
        }
    }
    for(const auto& key : INPUTS) {
        if(!job.isMember(key) || !job[key].isString() || is_empty_or_whitespace(job[key].asString())) {
            throw std::invalid_argument("invalid job");
        }
    }
    if(job["selected_node"].asString() != node) {
        throw std::invalid_argument("job does not match configured node");
    }
    if(is_empty_or_whitespace(api_key)) {
        throw std::invalid_argument("OPENROUTER_API_KEY is missing");
    }
    std::string hint = "";
    if(job.isMember("markup_hint")) {
        if(!job["markup_hint"].isString()) {
            throw std::invalid_argument("invalid markup hint");
        }
        hint = job["markup_hint"].asString();
    }

    std::string prompt = "Portiere die folgende Datei " + job["source_name"].asString() + " von " +
                         job["source_language"].asString() + " nach " + job["target_description"].asString() + ".\n";
    if(!hint.empty()) {
        prompt += hint + "\n";
    }
    prompt += "\n----- Beginn " + job["source_name"].asString() + " -----\n" +
              job["source_text"].asString() + "\n----- Ende " + job["source_name"].asString() + " -----";

    // Modelleinstellungen verarbeiten
    std::vector<std::string> models = MODELS;
    int attempts = ATTEMPTS;
    int model_timeout = MODEL_TIMEOUT;

    if(job.isMember("model_settings")) {
        const Json::Value& settings = job["model_settings"];
        if(!settings.isObject()) {
            throw std::invalid_argument("invalid model settings");
        }
        if(settings.isMember("models")) {
            const Json::Value& models_json = settings["models"];
            if(!models_json.isArray() || models_json.size() == 0 || models_json.size() > 10) {
                throw std::invalid_argument("invalid model settings");
            }
            models.clear();
            for(const auto& model_val : models_json) {
                if(!model_val.isString() || is_empty_or_whitespace(model_val.asString())) {
                    throw std::invalid_argument("invalid model settings");
                }
                models.push_back(model_val.asString());
            }
        }
        if(settings.isMember("attempts")) {
            if(!settings["attempts"].isInt()) {
                throw std::invalid_argument("invalid model settings");
            }
            int att = settings["attempts"].asInt();
            if(att < 1 || att > 3) {
                throw std::invalid_argument("invalid model settings");
            }
            attempts = att;
        }
        if(settings.isMember("timeout_seconds")) {
            if(!settings["timeout_seconds"].isInt()) {
                throw std::invalid_argument("invalid model settings");
            }
            int to = settings["timeout_seconds"].asInt();
            if(to < 1 || to > MODEL_TIMEOUT) {
                throw std::invalid_argument("invalid model settings");
            }
            model_timeout = to;
        }
    } else {
        char* override_env = std::getenv("ABSTRACTIONS_MODELL");
        if(override_env && strlen(override_env) > 0) {
            models = {std::string(override_env)};
        }
    }

    // Versuche, das Modell zu verwenden
    for(const auto& model : models) {
        for(int attempt = 1; attempt <= attempts; ++attempt) {
            Json::Value payload;
            payload["model"] = model;
            Json::Value message_system;
            message_system["role"] = "system";
            message_system["content"] = job["system_prompt"].asString();
            Json::Value message_user;
            message_user["role"] = "user";
            message_user["content"] = prompt;
            Json::Value messages(Json::arrayValue);
            messages.append(message_system);
            messages.append(message_user);
            payload["messages"] = messages;
            payload["temperature"] = 0.1;
            payload["max_tokens"] = 8000;

            Json::StreamWriterBuilder writer;
            writer["indentation"] = "";
            std::string post_data = Json::writeString(writer, payload);

            CurlResponse response = send_request(API_URL, post_data, api_key, model_timeout);

            if(response.http_code == 200) {
                if(response.data.length() > MAX_RESPONSE_BYTES) {
                    throw std::runtime_error("model response exceeds limit");
                }
                Json::Value json_response;
                Json::CharReaderBuilder reader;
                std::unique_ptr<Json::CharReader> const json_reader(reader.newCharReader());
                std::string parse_errors;
                bool parsingSuccessful = json_reader->parse(
                    response.data.c_str(),
                    response.data.c_str() + response.data.length(),
                    &json_response,
                    &parse_errors
                );
                if(!parsingSuccessful) {
                    continue;
                }
                if(json_response.isMember("choices") && json_response["choices"].isArray() &&
                   json_response["choices"].size() > 0) {
                    Json::Value choice = json_response["choices"][0];
                    if(choice.isMember("message") && choice["message"].isObject() &&
                       choice["message"].isMember("content") && choice["message"]["content"].isString() &&
                       (!choice.isMember("finish_reason") || choice["finish_reason"].asString() == "stop")) {
                        std::string code = choice["message"]["content"].asString();
                        if(!is_empty_or_whitespace(code)) {
                            Json::Value result;
                            for(const auto& key : IDENTITY) {
                                result[key] = job[key];
                            }
                            result["status"] = "ok";
                            result["code"] = code;
                            return result;
                        }
                    }
                }
            } else if(response.http_code == 400 || response.http_code == 401 ||
                      response.http_code == 402 || response.http_code == 404) {
                break;
            }

            // Warte vor dem nächsten Versuch
            int wait_time = std::min(1 << attempt, 20);
            std::this_thread::sleep_for(std::chrono::seconds(wait_time));
        }
    }
    throw std::runtime_error("no model returned a complete response");
}

// Hauptfunktion
int main(int argc, char* argv[]) {
    // Initialisiere cURL global
    curl_global_init(CURL_GLOBAL_ALL);

    std::string node;
    for(int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if(arg == "--node" && i + 1 < argc) {
            node = argv[++i];
        }
    }
    if(node.empty()) {
        std::cerr << "translation worker failed" << std::endl;
        curl_global_cleanup();
        return 1;
    }

    try {
        // Lese Eingabe von stdin
        std::ostringstream buffer;
        buffer << std::cin.rdbuf();
        std::string input_data = buffer.str();

        if(input_data.length() > MAX_REQUEST_BYTES) {
            throw std::runtime_error("request exceeds limit");
        }

        // Parse JSON-Eingabe
        Json::Value job;
        Json::CharReaderBuilder reader;
        std::unique_ptr<Json::CharReader> const json_reader(reader.newCharReader());
        std::string parse_errors;
        bool parsingSuccessful = json_reader->parse(
            input_data.c_str(),
            input_data.c_str() + input_data.length(),
            &job,
            &parse_errors
        );
        if(!parsingSuccessful) {
            throw std::runtime_error("failed to parse JSON input");
        }

        // Hole API-Schlüssel aus Umgebungsvariable
        const char* api_key_cstr = std::getenv("OPENROUTER_API_KEY");
        std::string api_key = api_key_cstr ? std::string(api_key_cstr) : "";

        // Führe Übersetzung durch
        Json::Value response = translate(job, node, api_key);

        // Serialisiere Antwort
        Json::StreamWriterBuilder writer;
        writer["indentation"] = "";
        std::string output_data = Json::writeString(writer, response);

        if(output_data.length() > MAX_RESPONSE_BYTES) {
            throw std::runtime_error("response exceeds limit");
        }

        std::cout << output_data << std::endl;

        curl_global_cleanup();
        return 0;
    } catch(const std::exception& e) {
        std::cerr << "translation worker failed" << std::endl;
        curl_global_cleanup();
        return 1;
    }
}
