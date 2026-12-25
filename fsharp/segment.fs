// abstraction-provenance: {"artifact_sha256": "97e3aaba7121d10f8aa3fc857fc163a2a044abef69b5f3ded971250a6e9b3a08", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "fsharp"}
// segment.go — portiert nach fsharp
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/segment.go
// Erzeugt: 2026-12-25 durch ABSTRACTIONS_MANAGER.py

type Segment = {
    Start: int
    Stop: int
    Text: string
    TextHash: string
    SegmentID: string
    Translated: string
    CacheKey: string
}
