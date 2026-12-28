// abstraction-provenance: {"artifact_sha256": "66f2cc383232127d944745f5ea783b5511f876345bed5ae184bac643becb5107", "source_sha256": "29d2e21ac4534f07cf98551e0c0155ed77ed0feeff6865d1958ea81545634e11", "target_language": "cpp"}
// placeholders.go — portiert nach cpp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/placeholders.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <regex>
#include <sstream>
#include <string>
#include <unordered_set>

namespace {
const std::regex& placeholderRe() {
    static const std::regex re("__OC_I18N_[0-9]+__");
    return re;
}
}

struct PlaceholderState {
    int counter;
    std::unordered_set<std::string> used;

    explicit PlaceholderState(const std::string& text) : counter(900000) {
        const std::regex& re = placeholderRe();
        for (std::sregex_iterator it(text.begin(), text.end(), re), end; it != end; ++it) {
            used.insert(it->str());
        }
    }

    std::string Next() {
        for (;;) {
            std::ostringstream oss;
            oss << "__OC_I18N_" << counter << "__";
            std::string candidate = oss.str();
            ++counter;
            if (used.find(candidate) != used.end()) {
                continue;
            }
            used.insert(candidate);
            return candidate;
        }
    }
};
