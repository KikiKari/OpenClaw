// abstraction-provenance: {"artifact_sha256": "8f05e67984f840fce86282a8765e0f333bb1291edd88831a419082cd7735b0a7", "source_sha256": "ed82b1410f121f3b1436d54099143d7010035ba702c64f21d2669fce9dd3f2ae", "target_language": "cpp"}
// format.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/Swabble/scripts/format.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <cstdlib>
#include <string>

int main(int argc, char** argv) {
    if (argc < 2) {
        return 1;
    }

    std::string root = argv[0];
    size_t slash = root.find_last_of('/');
    if (slash == std::string::npos) {
        return 1;
    }
    root = root.substr(0, slash + 1);

    std::string config = root + ".swiftformat";
    std::string sources = root + "Sources";

    return system(config.c_str()) != 0 || system(sources.c_str()) != 0;
}
