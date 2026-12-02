// abstraction-provenance: {"artifact_sha256": "a7153d28e8928d3b0ede6887d82a5bd0a32fee888744bb6a7ed340de09b1256d", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "cpp"}
// check_alive.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <cstdlib>
#include <ctime>
#include <iomanip>
#include <sstream>
#include <curl/curl.h>
#include <json/json.h>

// ---------------------------------------------------------------------------
// Constants — match tt_live.py's values, intentionally duplicated to keep
// this tool standalone. If tt_live.py's constants change, mirror them here.
// ---------------------------------------------------------------------------

const long REQUEST_TIMEOUT_SEC = 15;
const std::string TT_AID = "1988";  // TikTok webcast app id

const std::string USER_AGENT =
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

std::string now_iso() {
    // UTC ISO 8601 with trailing Z, second precision.
    std::time_t t = std::time(nullptr);
    std::tm* utc_time = std::gmtime(&t);
    std::ostringstream oss;
    oss << std::put_time(utc_time, "%Y-%m-%dT%H:%M:%SZ");
    return oss.str();
}

struct HttpResponse {
    long status_code;
    std::string body;
};

size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    size_t total_size = size * nmemb;
    userp->append(static_cast<char*>(contents), total_size);
    return total_size;
}

HttpResponse http_get(const std::string& url) {
    CURL* curl;
    CURLcode res;
    HttpResponse response{0, ""};

    curl = curl_easy_init();
    if (!curl) {
        return response;
    }

    std::string readBuffer;

    curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &readBuffer);
    curl_easy_setopt(curl, CURLOPT_USERAGENT, USER_AGENT.c_str());
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, REQUEST_TIMEOUT_SEC);
    curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);

    struct curl_slist* headers = nullptr;
    headers = curl_slist_append(headers, "Accept: text/html,application/json,*/*");
    headers = curl_slist_append(headers, "Accept-Language: en-US,en;q=0.9");
    headers = curl_slist_append(headers, "Referer: https://www.tiktok.com/");
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);

    res = curl_easy_perform(curl);
    if (res == CURLE_OK) {
        long http_code = 0;
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &http_code);
        response.status_code = http_code;
        response.body = readBuffer;
    } else {
        response.status_code = 0;
        response.body = "";
    }

    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    return response;
}

bool is_numeric(const std::string& str) {
    return !str.empty() && str.find_first_not_of("0123456789") == std::string::npos;
}

bool check_alive(const std::string& room_id) {
    /*
    Call webcast/room/check_alive for a single room_id.

    Endpoint:
      https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>

    Response shape:
      { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }

    Returns:
      true   if data[0].alive is truthy
      false  if data[0] exists and alive is falsy
      throws on any failure (non-200, JSON decode error, empty data array)
    */
    std::string url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=" + TT_AID + "&room_ids=" + room_id;
    HttpResponse resp = http_get(url);

    if (resp.status_code != 200 || resp.body.empty()) {
        throw std::runtime_error("HTTP request failed or empty response");
    }

    Json::CharReaderBuilder builder;
    Json::Value root;
    std::string errs;
    std::istringstream s(resp.body);
    if (!Json::parseFromStream(builder, s, &root, &errs)) {
        throw std::runtime_error("JSON parse error: " + errs);
    }

    const Json::Value data = root["data"];
    if (data.isArray() && data.size() > 0) {
        const Json::Value first = data[0];
        if (first.isObject() && first.isMember("alive")) {
            return first["alive"].asBool();
        }
    }

    throw std::runtime_error("No valid data in response");
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "usage: check_alive <room_id>\n";
        return 2;
    }

    std::string room_id = argv[1];
    // Trim whitespace from room_id
    room_id.erase(0, room_id.find_first_not_of(" \t\n\r"));
    room_id.erase(room_id.find_last_not_of(" \t\n\r") + 1);

    if (room_id.empty() || !is_numeric(room_id)) {
        std::cerr << "error: invalid room_id (must be numeric): \"" << argv[1] << "\"\n";
        return 2;
    }

    bool alive;
    try {
        alive = check_alive(room_id);
    } catch (const std::exception& e) {
        std::cerr << "error: failed to check room_id " << room_id << " (" << e.what() << ")\n";
        return 2;
    }

    Json::Value output;
    output["room_id"] = room_id;
    output["alive"] = alive;
    output["checked_at"] = now_iso();

    Json::StreamWriterBuilder writer;
    writer["indentation"] = "  ";
    std::cout << Json::writeString(writer, output) << std::endl;

    return alive ? 0 : 1;
}
