// abstraction-provenance: {"artifact_sha256": "3261ea77f07ce816ab36618e1c3ea80f31cf9cd74a3dae529f3335bcbe1a25dc", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "java"}
// segment.go — portiert nach java
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/segment.go
// Erzeugt: 2026-12-03 durch ABSTRACTIONS_MANAGER.py

class Segment {
    private int start;
    private int stop;
    private String text;
    private String textHash;
    private String segmentID;
    private String translated;
    private String cacheKey;

    public int getStart() { return start; }
    public void setStart(int start) { this.start = start; }

    public int getStop() { return stop; }
    public void setStop(int stop) { this.stop = stop; }

    public String getText() { return text; }
    public void setText(String text) { this.text = text; }

    public String getTextHash() { return textHash; }
    public void setTextHash(String textHash) { this.textHash = textHash; }

    public String getSegmentID() { return segmentID; }
    public void setSegmentID(String segmentID) { this.segmentID = segmentID; }

    public String getTranslated() { return translated; }
    public void setTranslated(String translated) { this.translated = translated; }

    public String getCacheKey() { return cacheKey; }
    public void setCacheKey(String cacheKey) { this.cacheKey = cacheKey; }
}
