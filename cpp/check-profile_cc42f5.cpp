// abstraction-provenance: {"artifact_sha256": "d21f42019d07465039a6f7af3557e42f1ed68f445c89c0fbbb01eebead4827a7", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "cpp"}
// check-profile.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <chrono>
#include <thread>
#include <nlohmann/json.hpp>
#include <curl/curl.h>
#include <libxml/HTMLparser.h>
#include <libxml/xpath.h>

using json = nlohmann::json;

// Callback function to write curl response to string
size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    size_t totalSize = size * nmemb;
    userp->append((char*)contents, totalSize);
    return totalSize;
}

std::string fetchPage(const std::string& url) {
    CURL* curl;
    CURLcode res;
    std::string readBuffer;

    curl = curl_easy_init();
    if(curl) {
        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &readBuffer);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
        res = curl_easy_perform(curl);
        curl_easy_cleanup(curl);
    }
    return readBuffer;
}

bool containsIgnoreCase(const std::string& str, const std::string& substr) {
    auto it = std::search(
        str.begin(), str.end(),
        substr.begin(), substr.end(),
        [](char ch1, char ch2) { return std::tolower(ch1) == std::tolower(ch2); }
    );
    return (it != str.end());
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        std::cerr << "Usage: ./check-profile <username>" << std::endl;
        return 1;
    }

    std::string username = argv[1];
    std::string url = "https://www.tiktok.com/@" + username;

    std::string htmlContent = fetchPage(url);
    if (htmlContent.empty()) {
        json result;
        result["error"] = true;
        result["message"] = "Failed to fetch page";
        std::cout << result.dump(2) << std::endl;
        return 1;
    }

    // Parse HTML content
    htmlDocPtr doc = htmlReadMemory(htmlContent.c_str(), htmlContent.size(), nullptr, nullptr, HTML_PARSE_RECOVER | HTML_PARSE_NOERROR | HTML_PARSE_NOWARNING);
    if (!doc) {
        json result;
        result["error"] = true;
        result["message"] = "Failed to parse HTML";
        std::cout << result.dump(2) << std::endl;
        return 1;
    }

    xmlXPathContextPtr context = xmlXPathNewContext(doc);
    if (!context) {
        xmlFreeDoc(doc);
        json result;
        result["error"] = true;
        result["message"] = "Failed to create XPath context";
        std::cout << result.dump(2) << std::endl;
        return 1;
    }

    // Simulate waiting and loading
    std::this_thread::sleep_for(std::chrono::seconds(2));

    bool liveIcon = false;
    bool liveBadge = false;
    bool hasLiveBorder = false;
    bool hasLiveLink = false;
    bool liveIndicator = false;

    // Check 1: data-e2e="live-icon"
    xmlXPathObjectPtr xpathObj = xmlXPathEvalExpression((xmlChar*)"//*[@data-e2e='live-icon']", context);
    if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
        liveIcon = true;
    }
    if (xpathObj) xmlXPathFreeObject(xpathObj);

    // Check 2: LIVE Badge (exakter Text-Match, nicht substring)
    xpathObj = xmlXPathEvalExpression((xmlChar*)"//*[text()='LIVE' or text()='live' or text()='Live']", context);
    if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
        liveBadge = true;
    }
    if (xpathObj) xmlXPathFreeObject(xpathObj);

    // Check 3: Roter Rahmen um Profilbild (vereinfacht)
    std::vector<std::string> profileSelectors = {
        "//img[@data-e2e='avatar']",
        "//div[@data-e2e='profile-avatar']//img",
        "//*[contains(@class,'avatar')]//img"
    };

    for (const auto& selector : profileSelectors) {
        xpathObj = xmlXPathEvalExpression((xmlChar*)selector.c_str(), context);
        if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
            // In a real implementation, we would need to evaluate CSS properties
            // This is a simplified placeholder
            hasLiveBorder = false; // Set to false as we cannot easily check styles
            if (hasLiveBorder) break;
        }
        if (xpathObj) xmlXPathFreeObject(xpathObj);
    }

    // Check 4: Live-Link
    xpathObj = xmlXPathEvalExpression((xmlChar*)"//a[contains(@href,'/live')]", context);
    if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
        hasLiveLink = true;
    }
    if (xpathObj) xmlXPathFreeObject(xpathObj);

    // Check 5: Live-Indikator Klasse
    xpathObj = xmlXPathEvalExpression((xmlChar*)"//*[@class[contains(.,'live-indicator')] or @class[contains(.,'LiveBadge')]]", context);
    if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
        liveIndicator = true;
    }
    if (xpathObj) xmlXPathFreeObject(xpathObj);

    bool isLive = liveIcon || liveBadge || hasLiveBorder || hasLiveLink || liveIndicator;

    json result;
    result["username"] = username;
    result["isLive"] = isLive;
    result["url"] = url;
    result["timestamp"] = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now().time_since_epoch()).count();
    
    json indicators;
    indicators["liveIcon"] = liveIcon;
    indicators["liveBadge"] = liveBadge;
    indicators["liveBorder"] = hasLiveBorder;
    indicators["liveLink"] = hasLiveLink;
    indicators["liveIndicator"] = liveIndicator;
    result["indicators"] = indicators;

    std::cout << result.dump(2) << std::endl;

    xmlXPathFreeContext(context);
    xmlFreeDoc(doc);

    return isLive ? 0 : 1;
}
