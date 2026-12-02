// abstraction-provenance: {"artifact_sha256": "a6c66653a7dfea92ac35a6863f73b617100bf26ddffea9aa8432028be29e5ef7", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "cpp"}
// check_alive.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <sstream>
#include <iomanip>
#include <ctime>
#include <curl/curl.h>
#include <json/json.h>

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

const long REQUEST_TIMEOUT_SEC = 15;
const std::string TT_AID = "1988"; // TikTok webcast app id

const std::string USER_AGENT =
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

std::string now_iso() {
    // UTC ISO 8601 with trailing Z, second precision.
    std::time_t t = std::time(nullptr);
    std::tm tm = *std::gmtime(&t);
    std::ostringstream oss;
    oss << std::put_time(&tm, "%Y-%m-%dT%H:%M:%SZ");
    return oss.str();
}

size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    size_t total_size = size * nmemb;
    userp->append((char*)contents, total_size);
    return total_size;
}

std::pair<long, std::string> http_get(const std::string& url) {
    /*
    GET a URL via libcurl. Returns (status, body).
    Returns (0, "") on URL/network/timeout errors.
    */
    CURL* curl;
    CURLcode res;
    std::string readBuffer;
    long statusCode = 0;

    curl = curl_easy_init();
    if (!curl) {
        return std::make_pair(0, "");
    }

    struct curl_slist* headers = nullptr;
    headers = curl_slist_append(headers, ("User-Agent: " + USER_AGENT).c_str());
    headers = curl_slist_append(headers, "Accept: text/html,application/json,*/*");
    headers = curl_slist_append(headers, "Accept-Language: en-US,en;q=0.9");
    headers = curl_slist_append(headers, "Referer: https://www.tiktok.com/");

    curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &readBuffer);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, REQUEST_TIMEOUT_SEC);
    curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);

    res = curl_easy_perform(curl);
    if (res != CURLE_OK) {
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        return std::make_pair(0, "");
    }

    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &statusCode);
    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);

    return std::make_pair(statusCode, readBuffer);
}

std::optional<bool> check_alive(const std::string& room_id) {
    /*
    Call webcast/room/check_alive for a single room_id.

    Endpoint:
      https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>

    Response shape:
      { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }

    Returns:
      true   if data[0].alive is truthy
      false  if data[0] exists and alive is falsy
      nullopt on any failure (non-200, JSON decode error, empty data array)
    */
    std::string url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=" +
                      TT_AID + "&room_ids=" + room_id;

    auto [status, body] = http_get(url);
    if (status != 200 || body.empty()) {
        return std::nullopt;
    }

    Json::Value root;
    Json::CharReaderBuilder builder;
    Json::String errs;
    std::istringstream ss(body);
    if (!Json::parseFromStream(builder, ss, &root, &errs)) {
        return std::nullopt;
    }

    const Json::Value data = root["data"];
    if (data.isArray() && !data.empty()) {
        const Json::Value first = data[0];
        if (first.isObject() && first.isMember("alive")) {
            return first["alive"].asBool();
        }
    }

    return std::nullopt;
}

// ---------------------------------------------------------------------------
// main
// ---------------------------------------------------------------------------

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "usage: check_alive <room_id>" << std::endl;
        return 2;
    }

    std::string room_id = argv[1];
    // Trim whitespace
    room_id.erase(0, room_id.find_first_not_of(" \t\n\r\f\v"));
    room_id.erase(room_id.find_last_not_of(" \t\n\r\f\v") + 1);

    if (room_id.empty()) {
        std::cerr << "error: invalid room_id (must be numeric): \"" << argv[1] << "\"" << std::endl;
        return 2;
    }

    // Check if all characters are digits
    for (char c : room_id) {
        if (!std::isdigit(c)) {
            std::cerr << "error: invalid room_id (must be numeric): \"" << argv[1] << "\"" << std::endl;
            return 2;
        }
    }

    auto alive_opt = check_alive(room_id);
    if (!alive_opt.has_value()) {
        std::cerr << "error: failed to check room_id " << room_id
                  << " (HTTP, parse, or empty response)" << std::endl;
        return 2;
    }

    bool alive = alive_opt.value();

    Json::Value out;
    out["room_id"] = room_id;
    out["alive"] = alive;
    out["checked_at"] = now_iso();

    Json::StreamWriterBuilder wbuilder;
    wbuilder["indentation"] = "  ";
    std::cout << Json::writeString(wbuilder, out) << std::endl;

    return alive ? 0 : 1;
}
