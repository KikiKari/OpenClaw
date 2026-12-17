// abstraction-provenance: {"artifact_sha256": "aa3cea89a40466f81b5ac39e83193eac0a7af996d00a918d9317ba8ec52c4402", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "cpp"}
// segment.go — portiert nach cpp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/segment.go
// Erzeugt: 2026-12-17 durch ABSTRACTIONS_MANAGER.py

#include <string>

struct Segment {
    int Start;
    int Stop;
    std::string Text;
    std::string TextHash;
    std::string SegmentID;
    std::string Translated;
    std::string CacheKey;
};
