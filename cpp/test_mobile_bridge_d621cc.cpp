// abstraction-provenance: {"artifact_sha256": "de0dd6a4c2dd67e5bada388cfaa79156ffa42ab721647eb94a698633a186013e", "source_sha256": "d621cc235822749be89b878ff4aa2281b7b365bec6ae097309a7992a2c988600", "target_language": "cpp"}
// test_mobile_bridge.cjs — portiert nach cpp
// Quelle: javascript, Projects@TikTok-Live-Companion:plugin-source/scripts/test_mobile_bridge.cjs
// Erzeugt: 2026-12-20 durch ABSTRACTIONS_MANAGER.py

#include <filesystem>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>
#include <cstdlib>
#include <stdexcept>

namespace fs = std::filesystem;

static std::string readFile(const fs::path& p) {
    std::ifstream f(p, std::ios::binary);
    if (!f) {
        throw std::runtime_error("Cannot open file: " + p.string());
    }
    std::ostringstream ss;
    ss << f.rdbuf();
    return ss.str();
}

static bool contains(const std::string& haystack, const std::string& needle) {
    return haystack.find(needle) != std::string::npos;
}

static void assertContains(const std::string& source, const std::string& needle) {
    if (!contains(source, needle)) {
        std::cerr << "Assertion failed: source does not contain \"" << needle << "\"" << std::endl;
        std::exit(1);
    }
}

static void assertNotContains(const std::string& source, const std::string& needle) {
    if (contains(source, needle)) {
        std::cerr << "Assertion failed: source contains \"" << needle << "\"" << std::endl;
        std::exit(1);
    }
}

static fs::path getExecutableDir(const char* argv0) {
    fs::path p(argv0);
    if (p.has_parent_path()) {
        return fs::absolute(p).parent_path();
    }
    return fs::current_path();
}

int main(int argc, char* argv[]) {
    try {
        fs::path scriptDir = getExecutableDir(argv[0]);
        fs::path root = fs::absolute(scriptDir / "..").lexically_normal();
        fs::path bridgePath = root / "mobile-shared" / "webview-bridge.js";
        std::string source = readFile(bridgePath);

        assertContains(source, "location.hostname !== \"www.tiktok.com\"");
        assertContains(source, "root.top === root");
        assertContains(source, "if (!isTop) return");
        assertContains(source, "MAX_MESSAGE_BYTES = 64 * 1024");
        assertContains(source, "MAX_AUDIO_SECONDS = 12");
        assertContains(source, "QUICK_RECOVER_RELOAD_COOLDOWN_MS = 400");
        assertContains(source, "ALLOWED_COMMANDS");
        assertContains(source, "\"set-auto-reconnect\"");
        assertContains(source, "\"set-limiter\"");
        assertContains(source, "\"scan-recommendations\"");
        assertContains(source, "\"cancel-recommendation-scan\"");
        assertContains(source, "MAX_MEDIA_URLS = 12");
        assertContains(source, "const mediaUrls = new Map()");
        assertContains(source, "emit(\"media-url\"");
        assertContains(source, "addEventListener(\"message\"");
        assertNotContains(source, ".send =");
        assertNotContains(source, "document.cookie");
        assertNotContains(source, "localStorage");
        assertContains(source, "FORCE_RETURN_KEY = \"tlc-force-return\"");
        assertContains(source, "sessionStorage.getItem(FORCE_RETURN_KEY)");
        assertNotContains(source, "sessionStorage.clear");
        assertNotContains(source, "innerHTML");

        auto getEnvOr = [](const char* name, const fs::path& fallback) -> fs::path {
            const char* val = std::getenv(name);
            if (val && *val) return fs::path(val);
            return fallback;
        };

        fs::path iosBase = getEnvOr("TLC_IOS_ROOT", root / "..");
        fs::path androidBase = getEnvOr("TLC_ANDROID_ROOT", root / "..");

        std::vector<fs::path> copies = {
            iosBase / "mobile" / "ios" / "Resources" / "webview-bridge.js",
            androidBase / "mobile" / "android" / "app" / "src" / "main" / "res" / "raw" / "webview_bridge.js"
        };

        for (const auto& copy : copies) {
            std::string copySource = readFile(copy);
            if (copySource != source) {
                std::cerr << "Bridge copy drifted: " << copy.string() << std::endl;
                return 1;
            }
        }

        std::cout << "PASS: mobile bridge origin, main-frame, size, command, audio-duration and storage guards" << std::endl;
        return 0;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
}
