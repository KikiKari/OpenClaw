#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "2cbed6ce0e4cf27270057b4bb95680493517e7d2c52765b3a1607b0ecae78898", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "python"}
# segment.go — portiert nach python
# Quelle: go, Manager: segment.go
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

from dataclasses import dataclass


@dataclass
class Segment:
    Start: int = 0
    Stop: int = 0
    Text: str = ""
    TextHash: str = ""
    SegmentID: str = ""
    Translated: str = ""
    CacheKey: str = ""
