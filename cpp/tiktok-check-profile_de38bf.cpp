// abstraction-provenance: {"artifact_sha256": "621c328218fec945940ce4bd925002578eadfeb2841b05eabd9fc04caaa3d87f", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "cpp"}
// tiktok-check-profile.js — portiert nach cpp
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <curl/curl.h>
#include <nlohmann/json.hpp>

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cmath>
#include <csignal>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <iomanip>
#include <iostream>
#include <netinet/in.h>
#include <sstream>
#include <stdexcept>
#include <string>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <thread>
#include <unistd.h>
#include <vector>

using json = nlohmann::json;

static size_t writeCallback(char* data, size_t size, size_t count, void* userData) {
    auto* response = static_cast<std::string*>(userData);
    response->append(data, size * count);
    return size * count;
}

struct HttpResponse {
    long status = 0;
    std::string body;
};

static HttpResponse httpRequest(const std::string& method, const std::string& url, const std::string& body = "") {
    CURL* curl = curl_easy_init();
    if (!curl) {
        throw std::runtime_error("Unable to initialize HTTP client");
    }

    HttpResponse response;
    curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
    curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, method.c_str());
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, writeCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response.body);
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT_MS, 1000L);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT_MS, 35000L);

    struct curl_slist* headers = nullptr;
    if (method == "POST") {
        headers = curl_slist_append(headers, "Content-Type: application/json");
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(curl, CURLOPT_POSTFIELDS, body.c_str());
        curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE, static_cast<long>(body.size()));
    }

    CURLcode result = curl_easy_perform(curl);
    if (result == CURLE_OK) {
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response.status);
    }

    if (headers) curl_slist_free_all(headers);
    curl_easy_cleanup(curl);

    if (result != CURLE_OK) {
        throw std::runtime_error(std::string("HTTP request failed: ") + curl_easy_strerror(result));
    }
    return response;
}

static json requestJson(const std::string& method, const std::string& url, const json& body = json::object()) {
    HttpResponse response = httpRequest(method, url, method == "POST" ? body.dump() : "");
    json parsed;
    try {
        parsed = response.body.empty() ? json::object() : json::parse(response.body);
    } catch (...) {
        throw std::runtime_error("Invalid response from ChromeDriver");
    }

    if (response.status < 200 || response.status >= 300) {
        std::string message = "ChromeDriver request failed";
        if (parsed.contains("value") && parsed["value"].is_object() &&
            parsed["value"].contains("message") && parsed["value"]["message"].is_string()) {
            message = parsed["value"]["message"].get<std::string>();
        }
        throw std::runtime_error(message);
    }
    return parsed;
}

static int findFreePort() {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) throw std::runtime_error("Unable to allocate a local port");

    sockaddr_in address{};
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    address.sin_port = 0;

    if (bind(fd, reinterpret_cast<sockaddr*>(&address), sizeof(address)) != 0) {
        close(fd);
        throw std::runtime_error("Unable to allocate a local port");
    }

    socklen_t length = sizeof(address);
    if (getsockname(fd, reinterpret_cast<sockaddr*>(&address), &length) != 0) {
        close(fd);
        throw std::runtime_error("Unable to determine local port");
    }

    int port = ntohs(address.sin_port);
    close(fd);
    return port;
}

class ChromeDriver {
public:
    ChromeDriver() : port_(findFreePort()) {
        pid_ = fork();
        if (pid_ < 0) throw std::runtime_error("Unable to start ChromeDriver");

        if (pid_ == 0) {
            int nullFd = open("/dev/null", O_WRONLY);
            if (nullFd >= 0) {
                dup2(nullFd, STDOUT_FILENO);
                dup2(nullFd, STDERR_FILENO);
                close(nullFd);
            }
            std::string portArg = "--port=" + std::to_string(port_);
            execlp("chromedriver", "chromedriver", portArg.c_str(), "--allowed-ips=127.0.0.1", static_cast<char*>(nullptr));
            _exit(127);
        }

        baseUrl_ = "http://127.0.0.1:" + std::to_string(port_);
        bool ready = false;
        for (int i = 0; i < 100; ++i) {
            int status = 0;
            if (waitpid(pid_, &status, WNOHANG) == pid_) {
                pid_ = -1;
                throw std::runtime_error("Unable to start ChromeDriver");
            }
            try {
                HttpResponse response = httpRequest("GET", baseUrl_ + "/status");
                if (response.status == 200) {
                    ready = true;
                    break;
                }
            } catch (...) {
            }
            std::this_thread::sleep_for(std::chrono::milliseconds(100));
        }

        if (!ready) {
            stop();
            throw std::runtime_error("ChromeDriver did not become ready");
        }
    }

    ~ChromeDriver() {
        stop();
    }

    const std::string& baseUrl() const {
        return baseUrl_;
    }

private:
    void stop() {
        if (pid_ > 0) {
            kill(pid_, SIGTERM);
            int status = 0;
            waitpid(pid_, &status, 0);
            pid_ = -1;
        }
    }

    int port_;
    pid_t pid_ = -1;
    std::string baseUrl_;
};

static std::string isoTimestamp() {
    using namespace std::chrono;
    auto now = system_clock::now();
    auto millisecondsPart = duration_cast<milliseconds>(now.time_since_epoch()) % 1000;
    std::time_t time = system_clock::to_time_t(now);
    std::tm utc{};
    gmtime_r(&time, &utc);

    std::ostringstream out;
    out << std::put_time(&utc, "%Y-%m-%dT%H:%M:%S")
        << '.' << std::setw(3) << std::setfill('0') << millisecondsPart.count() << 'Z';
    return out.str();
}

static void rejectBusyNode() {
    const char* rawLimit = std::getenv("TIKTOK_MAX_LOAD_PER_CPU");
    if (!rawLimit) return;

    char* end = nullptr;
    errno = 0;
    double limit = std::strtod(rawLimit, &end);
    if (end == rawLimit || errno == ERANGE || !std::isfinite(limit) || limit <= 0) return;

    long cpuCount = sysconf(_SC_NPROCESSORS_ONLN);
    if (cpuCount < 1) cpuCount = 1;

    double loads[3] = {0.0, 0.0, 0.0};
    if (getloadavg(loads, 3) < 1) return;

    double normalizedLoad = loads[0] / static_cast<double>(cpuCount);
    if (normalizedLoad > limit) {
        std::cerr << "NODE_BUSY normalizedLoad=" << std::fixed << std::setprecision(2)
                  << normalizedLoad << " limit=" << limit << '\n';
        std::exit(75);
    }
}

static std::string decodeBase64(const std::string& input) {
    static const std::string alphabet =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string output;
    int value = 0;
    int bits = -8;

    for (unsigned char c : input) {
        if (c == '=') break;
        auto position = alphabet.find(static_cast<char>(c));
        if (position == std::string::npos) continue;
        value = (value << 6) | static_cast<int>(position);
        bits += 6;
        if (bits >= 0) {
            output.push_back(static_cast<char>((value >> bits) & 0xFF));
            bits -= 8;
        }
    }
    return output;
}

static void sleepMilliseconds(int milliseconds) {
    std::this_thread::sleep_for(std::chrono::milliseconds(milliseconds));
}

static json executeScript(const std::string& baseUrl, const std::string& sessionId,
                          const std::string& script, const json& arguments = json::array()) {
    json response = requestJson("POST", baseUrl + "/session/" + sessionId + "/execute/sync",
                               {{"script", script}, {"args", arguments}});
    return response.value("value", json());
}

static json checkLiveStatus(const std::string& username) {
    ChromeDriver driver;
    std::string sessionId;
    bool sessionCreated = false;

    try {
        json chromeOptions = {
            {"args", json::array({
                "--headless=new",
                "--disable-gpu",
                "--no-sandbox",
                "--disable-dev-shm-usage",
                "--window-size=1920,1080",
                "--user-agent=Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
            })}
        };
        if (access("/snap/bin/chromium", X_OK) == 0) {
            chromeOptions["binary"] = "/snap/bin/chromium";
        }

        json capabilities = {
            {"capabilities", {
                {"alwaysMatch", {
                    {"browserName", "chrome"},
                    {"goog:chromeOptions", chromeOptions}
                }}
            }}
        };

        json created = requestJson("POST", driver.baseUrl() + "/session", capabilities);
        sessionId = created.at("value").at("sessionId").get<std::string>();
        sessionCreated = true;

        requestJson("POST", driver.baseUrl() + "/session/" + sessionId + "/timeouts",
                    {{"implicit", 0}, {"pageLoad", 30000}, {"script", 30000}});

        std::string profileUrl = "https://www.tiktok.com/@" + username;
        requestJson("POST", driver.baseUrl() + "/session/" + sessionId + "/url",
                    {{"url", profileUrl}});

        sleepMilliseconds(2000);

        const std::string firstCookieScript = R"JS(
            const buttons = Array.from(document.querySelectorAll('button, [data-e2e="cookie-banner-accept"]'));
            const button = buttons.find(el =>
                (el.tagName.toLowerCase() === 'button' &&
                    ((el.innerText || el.textContent || '').includes('Verstanden') ||
                     (el.innerText || el.textContent || '').includes('Accept'))) ||
                el.getAttribute('data-e2e') === 'cookie-banner-accept'
            );
            if (!button) return false;
            try { button.click(); } catch (e) {}
            return true;
        )JS";

        bool firstCookieFound = executeScript(driver.baseUrl(), sessionId, firstCookieScript).get<bool>();
        if (firstCookieFound) sleepMilliseconds(1000);

        const std::string cookieVariantScript = R"JS(
            const selector = arguments[0];
            let button = null;
            if (selector === 'button.TUXButton:has-text("Accept")') {
                button = Array.from(document.querySelectorAll('button.TUXButton'))
                    .find(el => (el.innerText || el.textContent || '').includes('Accept'));
            } else if (selector === '[data-testid="cookie-policy-banner-accept"]') {
                button = document.querySelector(selector);
            } else {
                const text = selector.includes('Alle akzeptieren') ? 'Alle akzeptieren' :
                             selector.includes('Akzeptieren') ? 'Akzeptieren' :
                             selector.includes('Allow all') ? 'Allow all' : 'Accept all';
                button = Array.from(document.querySelectorAll('button'))
                    .find(el => (el.innerText || el.textContent || '').includes(text));
            }
            if (!button) return false;
            try { button.click(); } catch (e) {}
            return true;
        )JS";

        const std::vector<std::string> cookieSelectors = {
            "button:has-text(\"Akzeptieren\")",
            "button:has-text(\"Alle akzeptieren\")",
            "button:has-text(\"Allow all\")",
            "button:has-text(\"Accept all\")",
            "button.TUXButton:has-text(\"Accept\")",
            "[data-testid=\"cookie-policy-banner-accept\"]"
        };

        for (const auto& selector : cookieSelectors) {
            bool found = executeScript(driver.baseUrl(), sessionId, cookieVariantScript,
                                       json::array({selector})).get<bool>();
            if (found) {
                sleepMilliseconds(500);
                break;
            }
        }

        sleepMilliseconds(3000);

        // Warten auf Netzwerkruhe wird durch die maximale Wartezeit des ursprünglichen Prüfers abgebildet.
        sleepMilliseconds(5000);
        sleepMilliseconds(2000);

        const char* debug = std::getenv("DEBUG");
        if (debug && std::string(debug) == "1") {
            json screenshot = requestJson("GET", driver.baseUrl() + "/session/" + sessionId + "/screenshot");
            std::string base64 = screenshot.at("value").get<std::string>();
            std::string image = decodeBase64(base64);
            std::string path = "/tmp/tiktok-" + username + ".png";
            int fd = open(path.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0644);
            if (fd >= 0) {
                size_t written = 0;
                while (written < image.size()) {
                    ssize_t result = write(fd, image.data() + written, image.size() - written);
                    if (result <= 0) break;
                    written += static_cast<size_t>(result);
                }
                close(fd);
            }
        }

        const std::string indicatorsScript = R"JS(
            const username = arguments[0];
            const visible = el => {
                if (!el) return false;
                const style = window.getComputedStyle(el);
                return style.display !== 'none' &&
                       style.visibility !== 'hidden' &&
                       el.getClientRects().length > 0;
            };

            const profileRoots = Array.from(document.querySelectorAll(
                '[data-e2e="creator-page-header"], [data-e2e="profile-avatar"]'
            ));
            const findInRoots = selector => {
                for (const root of profileRoots) {
                    const found = root.querySelector(selector);
                    if (found) return found;
                }
                return null;
            };

            const liveIcon = visible(findInRoots('[data-e2e="live-icon"]'));

            let liveBadge = false;
            for (const root of profileRoots) {
                const elements = [root, ...root.querySelectorAll('*')];
                if (elements.some(el => (el.innerText || el.textContent || '').trim().toUpperCase() === 'LIVE' && visible(el))) {
                    liveBadge = true;
                    break;
                }
            }

            const profileSelectors = [
                'img[data-e2e="avatar"]',
                'div[data-e2e="profile-avatar"] img',
                '[data-e2e="creator-page-header"] img[alt*="profile"]'
            ];

            let liveBorder = false;
            for (const selector of profileSelectors) {
                const images = Array.from(document.querySelectorAll(selector));
                for (const image of images) {
                    const style = window.getComputedStyle(image);
                    const parentStyle = image.parentElement ? window.getComputedStyle(image.parentElement) : null;
                    const colors = [
                        style.borderColor,
                        style.outlineColor,
                        parentStyle ? parentStyle.borderColor : null
                    ];

                    for (const color of colors) {
                        if (color && (
                            color.includes('255') ||
                            color.includes('red') ||
                            color.includes('rgb(254') ||
                            color.includes('fe2c55') ||
                            color.includes('#fe2c')
                        )) {
                            liveBorder = true;
                            break;
                        }
                    }

                    if (!liveBorder && style.boxShadow &&
                        (style.boxShadow.includes('255') || style.boxShadow.includes('254'))) {
                        liveBorder = true;
                    }
                    if (liveBorder) break;
                }
                if (liveBorder) break;
            }

            const liveLink = Array.from(document.querySelectorAll('a[href]'))
                .some(anchor => anchor.href.includes('/@' + username + '/live'));

            const liveIndicator = visible(findInRoots('[class*="live-indicator"], div[class*="LiveBadge"]'));

            return {
                liveIcon,
                liveBadge,
                liveBorder,
                liveLink,
                liveIndicator
            };
        )JS";

        json indicators = executeScript(driver.baseUrl(), sessionId, indicatorsScript, json::array({username}));
        bool liveIcon = indicators.value("liveIcon", false);
        bool liveBadge = indicators.value("liveBadge", false);
        bool liveBorder = indicators.value("liveBorder", false);
        bool liveLink = indicators.value("liveLink", false);
        bool liveIndicator = indicators.value("liveIndicator", false);
        bool isLive = liveIcon || liveBadge || liveBorder || liveLink || liveIndicator;

        json output = {
            {"username", username},
            {"isLive", isLive},
            {"timestamp", isoTimestamp()},
            {"indicators", {
                {"liveIcon", liveIcon},
                {"liveBadge", liveBadge},
                {"liveBorder", liveBorder},
                {"liveLink", liveLink},
                {"liveIndicator", liveIndicator}
            }}
        };

        requestJson("DELETE", driver.baseUrl() + "/session/" + sessionId);
        sessionCreated = false;
        return output;
    } catch (...) {
        if (sessionCreated) {
            try {
                requestJson("DELETE", driver.baseUrl() + "/session/" + sessionId);
            } catch (...) {
            }
        }
        throw;
    }
}

int main(int argc, char* argv[]) {
    curl_global_init(CURL_GLOBAL_DEFAULT);

    if (argc < 2 || !argv[1][0]) {
        std::cerr << "Usage: tiktok-check-profile <username>\n";
        curl_global_cleanup();
        return 1;
    }

    std::string username = argv[1];
    while (!username.empty() && username.front() == '@') {
        username.erase(username.begin());
    }

    if (username.empty()) {
        std::cerr << "Username must not be empty\n";
        curl_global_cleanup();
        return 1;
    }

    rejectBusyNode();

    try {
        json result = checkLiveStatus(username);
        bool isLive = result.at("isLive").get<bool>();
        std::cout << result.dump(2) << '\n';
        curl_global_cleanup();
        return isLive ? 0 : 1;
    } catch (const std::exception& error) {
        std::cerr << json({
            {"error", true},
            {"message", error.what()},
            {"stack", error.what()},
            {"timestamp", isoTimestamp()}
        }).dump() << '\n';
        curl_global_cleanup();
        return 1;
    } catch (...) {
        std::cerr << json({
            {"error", true},
            {"message", "Unknown error"},
            {"timestamp", isoTimestamp()}
        }).dump() << '\n';
        curl_global_cleanup();
        return 1;
    }
}
