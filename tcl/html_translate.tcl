#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "42553e5caae5b0c2974ac90e011129dab99a3078ee5ef32577a089e4ed63e95c", "source_sha256": "04efde297083102c20b5caf33f76d4e5638a8f6b50c3d7c5e9b15e889a91b227", "target_language": "tcl"}
# html_translate.go — portiert nach tcl
# Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/html_translate.go
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

package require http
package require json
package require tdom

# Interface to a translator object (simulated as a Tcl command)
# The translator must implement a method: translate context text srcLang tgtLang
# For simplicity, we assume a global translator command exists that can be called like:
#   [translator translate $context $text $srcLang $tgtLang]
# If no translator is defined, we define a dummy one that returns the text unchanged.

# Default dummy translator (replace with real implementation as needed)
proc translator {cmd args} {
    switch $cmd {
        translate {
            lassign $args context text srcLang tgtLang
            return $text
        }
        default {
            error "unknown translator command: $cmd"
        }
    }
}

# htmlBlockSpan: extract start/stop positions from HTML block
# In Tcl, we parse the Markdown and find HTML blocks manually
proc htmlBlockSpan {block source} {
    # block is a list of {start stop} pairs for lines
    if {[llength $block] == 0} {
        return {0 0 false}
    }
    set start [lindex [lindex $block 0] 0]
    set lastLine [lindex $block end]
    set stop [lindex $lastLine 1]
    if {$start >= $stop} {
        return {0 0 false}
    }
    return [list $start $stop true]
}

# applyHTMLReplacements: apply sorted replacements to body
proc applyHTMLReplacements {body replacements} {
    if {[llength $replacements] == 0} {
        return $body
    }
    # Sort replacements by Start
    set sortedReplacements [lsort -integer -index 0 $replacements]
    set out {}
    set last 0
    foreach rep $sortedReplacements {
        lassign $rep start stop value
        if {$start < $last} {
            continue
        }
        lappend out [string range $body $last $start-1]
        lappend out $value
        set last $stop
    }
    lappend out [string range $body $last end]
    return [join $out ""]
}

# translateHTMLBlock: translate HTML content inside blocks
proc translateHTMLBlock {ctx translator htmlText srcLang tgtLang} {
    set tokenizer [dom parse $htmlText]
    set doc [$tokenizer documentElement]
    set out {}
    set skipDepth 0

    # Walk the DOM tree
    proc walkDom {node skipDepth outVar} {
        upvar 1 $outVar out
        set tag [string tolower [$node nodeName]]
        switch [$node nodeType] {
            ELEMENT_NODE {
                if {[isSkipTag $tag]} {
                    incr skipDepth
                }
                # Serialize node
                lappend out [$node asXML]
                if {$skipDepth > 0} {
                    # Skip children if in skip mode
                    return $skipDepth
                }
                foreach child [$node childNodes] {
                    set skipDepth [walkDom $child $skipDepth out]
                }
                if {[isSkipTag $tag]} {
                    incr skipDepth -1
                }
            }
            TEXT_NODE {
                set raw [$node nodeValue]
                if {[shouldTranslateHTMLText $skipDepth $raw]} {
                    # Call translator
                    set translated [translator translate {} $raw $::srcLang $::tgtLang]
                    lappend out $translated
                } else {
                    lappend out $raw
                }
            }
            COMMENT_NODE {
                lappend out "<!--[$node nodeValue]-->"
            }
            CDATA_SECTION_NODE {
                lappend out "<![CDATA[$[$node nodeValue]]]>"
            }
            PROCESSING_INSTRUCTION_NODE {
                lappend out "<?[$node target] [$node nodeValue]?>"
            }
            DOCUMENT_NODE {
                foreach child [$node childNodes] {
                    set skipDepth [walkDom $child $skipDepth out]
                }
            }
            default {
                # Ignore other node types
            }
        }
        return $skipDepth
    }

    set ::srcLang $srcLang
    set ::tgtLang $tgtLang
    walkDom $doc 0 out
    $tokenizer delete
    return [join $out ""]
}

proc shouldTranslateHTMLText {skipDepth text} {
    if {[string trim $text] eq ""} {
        return 0
    }
    return [expr {$skipDepth == 0}]
}

proc isSkipTag {tag} {
    switch -- $tag {
        code - pre - script - style {
            return 1
        }
        default {
            return 0
        }
    }
}

# translateHTMLBlocks: main function to translate HTML blocks in Markdown
proc translateHTMLBlocks {ctx translator body srcLang tgtLang} {
    # Parse Markdown to HTML blocks using tdom + custom parsing
    # Since goldmark is not available in Tcl, we simulate by finding HTML blocks manually
    # A simple heuristic: lines starting with '<' and containing valid HTML tags
    set source $body
    set replacements {}

    # Split into lines and find HTML blocks
    set lines [split $source "\n"]
    set i 0
    set inBlock 0
    set blockStart -1
    set blockLines {}

    foreach line $lines {
        set trimmed [string trim $line]
        if {!$inBlock && [regexp {^<\w+} $trimmed]} {
            set inBlock 1
            set blockStart $i
            set blockLines [list [list $i [string length $line]]]
        } elseif {$inBlock} {
            if {[regexp {^</\w+>} $trimmed] || [regexp {^<\w+.* />} $trimmed] || [regexp {^<.* />} $trimmed]} {
                lappend blockLines [list $i [string length $line]]
            } else {
                # End of block
                set inBlock 0
                lassign [htmlBlockSpan $blockLines $source] start stop ok
                if {$ok} {
                    set htmlText [string range $source $start $stop-1]
                    set translated [translateHTMLBlock $ctx $translator $htmlText $srcLang $tgtLang]
                    lappend replacements [list $start $stop $translated]
                }
                set blockLines {}
            }
        }
        incr i
    }

    # Handle last block if still open
    if {$inBlock} {
        lassign [htmlBlockSpan $blockLines $source] start stop ok
        if {$ok} {
            set htmlText [string range $source $start $stop-1]
            set translated [translateHTMLBlock $ctx $translator $htmlText $srcLang $tgtLang]
            lappend replacements [list $start $stop $translated]
        }
    }

    if {[llength $replacements] == 0} {
        return $body
    }

    return [applyHTMLReplacements $body $replacements]
}
