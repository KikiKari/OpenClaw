// abstraction-provenance: {"artifact_sha256": "2888776be6e1ae12ff691e899eb6abc9742c53eb67037feb06845a6298a8c5eb", "source_sha256": "35076a5fe68683dcad28e14e21a10a4541844cfd8db1b67abfe35c6d94bf126b", "target_language": "cpp"}
// order.go — portiert nach cpp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/order.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <vector>
#include <string>
#include <filesystem>
#include <algorithm>
#include <system_error>

std::pair<std::vector<std::string>, std::error_code> orderFiles(const std::string& docsRoot, const std::vector<std::string>& files) {
    namespace fs = std::filesystem;
    struct OrderedFile {
        std::string path;
        std::string rel;
    };
    std::vector<OrderedFile> entries;
    entries.reserve(files.size());
    std::error_code ec;
    fs::path rootPath = docsRoot;
    for (const auto& file : files) {
        fs::path absPath = fs::absolute(file, ec);
        if (ec) {
            return {{}, ec};
        }
        fs::path relPath;
        try {
            relPath = fs::relative(absPath, rootPath);
        } catch (const fs::filesystem_error&) {
            relPath = absPath;
        }
        entries.push_back({file, relPath.string()});
    }
    if (entries.empty()) {
        return {{}, {}};
    }
    std::sort(entries.begin(), entries.end(), [](const OrderedFile& a, const OrderedFile& b) {
        return a.rel < b.rel;
    });
    std::vector<std::string> ordered;
    ordered.reserve(entries.size());
    for (const auto& entry : entries) {
        ordered.push_back(entry.path);
    }
    return {ordered, {}};
}
