#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "46541b9f1e96c825f3b5c12036933cc94557e7036ff989a898c899bdb110eaa5", "source_sha256": "92c640ef6b4506727499f1187d3ecbb5ddca8bdcb76a1382234fb6a99203461a", "target_language": "tcl"}
# segment.go — portiert nach tcl
# Quelle: go, Manager: segment.go
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# Segment structure definition in Tcl
# Represents a segment with start, stop indices, text, hash, ID, translation, and cache key
# In Tcl, this is represented as a list or an associative array.
# Here we define a procedure to create and manage a Segment object.

proc createSegment {start stop text textHash segmentID translated cacheKey} {
    # Returns a list representing the Segment struct
    # Format: {Start Stop Text TextHash SegmentID Translated CacheKey}
    list $start $stop $text $textHash $segmentID $translated $cacheKey
}

proc getSegmentField {segment fieldName} {
    # Returns the value of the specified field from the segment list
    # Fields: Start, Stop, Text, TextHash, SegmentID, Translated, CacheKey
    switch $fieldName {
        Start { lindex $segment 0 }
        Stop { lindex $segment 1 }
        Text { lindex $segment 2 }
        TextHash { lindex $segment 3 }
        SegmentID { lindex $segment 4 }
        Translated { lindex $segment 5 }
        CacheKey { lindex $segment 6 }
        default { error "Unknown field: $fieldName" }
    }
}

proc setSegmentField {segment fieldName value} {
    # Sets the value of the specified field in the segment list
    switch $fieldName {
        Start { lset $segment 0 $value }
        Stop { lset $segment 1 $value }
        Text { lset $segment 2 $value }
        TextHash { lset $segment 3 $value }
        SegmentID { lset $segment 4 $value }
        Translated { lset $segment 5 $value }
        CacheKey { lset $segment 6 $value }
        default { error "Unknown field: $fieldName" }
    }
}

# Example usage:
# set mySegment [createSegment 0 10 "Hello World" "abc123" "seg_001" "Hallo Welt" "key_001"]
# puts [getSegmentField $mySegment Text]
# setSegmentField $mySegment Translated "Grüß Gott"
# puts [getSegmentField $mySegment Translated]
