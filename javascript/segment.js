#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "3136e73cfa1a25e70952137fada6e42f9dbf9106a497648aca44330c3d792322", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "javascript"}
// segment.go — portiert nach javascript
// Quelle: go, Manager: segment.go
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

class Segment {
  constructor({
    Start = 0,
    Stop = 0,
    Text = "",
    TextHash = "",
    SegmentID = "",
    Translated = "",
    CacheKey = "",
  } = {}) {
    this.Start = Start;
    this.Stop = Stop;
    this.Text = Text;
    this.TextHash = TextHash;
    this.SegmentID = SegmentID;
    this.Translated = Translated;
    this.CacheKey = CacheKey;
  }
}

module.exports = { Segment };
