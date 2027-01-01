#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "f76276896dedbe602205474498385b6d762bc90a31ec44938f6acd337cd2be26", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "powershell"}
# segment.go — portiert nach powershell
# Quelle: go, Manager: segment.go
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

class Segment {
    [long]$Start = 0
    [long]$Stop = 0
    [string]$Text = ''
    [string]$TextHash = ''
    [string]$SegmentID = ''
    [string]$Translated = ''
    [string]$CacheKey = ''
}
