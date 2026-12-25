<?php
// abstraction-provenance: {"artifact_sha256": "476143e8c61184d7ab0f3c9a8c185e62e052ff7e8ba11ce3d5575221d23731a2", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "php"}
// segment.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/segment.go
// Erzeugt: 2026-12-25 durch ABSTRACTIONS_MANAGER.py
class Segment
{
    public $Start;
    public $Stop;
    public $Text;
    public $TextHash;
    public $SegmentID;
    public $Translated;
    public $CacheKey;
}
