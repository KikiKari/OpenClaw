#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "53692bdf1b9b4112193276b4ab68f084e761aefc6d96fef8a0e191dafa13e9b4", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "tcl"}
# check-profile.js — portiert nach tcl
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# LEGACY PROTOTYPE: broad visual selectors may produce false positives.
# Use tiktok-monitor/tiktok_dispatch.py for account-scoped classification.

package require http
package require tls
package require json
package require dom
package require css

# Enable HTTPS support
http::register https 443 [list ::tls::socket]

proc main {argv} {
    if {[llength $argv] == 0} {
        puts stderr "Usage: tclsh check-profile.tcl <username>"
        exit 1
    }
    
    set username [lindex $argv 0]
    
    # Since Tcl doesn't have native browser automation like Playwright,
    # we'll fetch the profile page and parse HTML to detect live indicators
    
    set url "https://www.tiktok.com/@$username"
    
    set token [http::geturl $url -timeout 30000]
    set status [http::status $token]
    
    if {$status ne "ok"} {
        set code [http::ncode $token]
        http::cleanup $token
        puts [json::encode [dict create error true message "HTTP Error: $code"]]
        exit 1
    }
    
    set html [http::data $token]
    http::cleanup $token
    
    # Parse HTML with simple string matching since full DOM parsing is complex in Tcl
    set isLive false
    set indicators [dict create]
    
    # Check 1: data-e2e="live-icon"
    set liveIcon [string match "*data-e2e=\"live-icon\"*" $html]
    dict set indicators liveIcon $liveIcon
    
    # Check 2: LIVE text (exact match)
    set liveBadge [expr {
        [string match "*LIVE<*>" $html] || 
        [string match "*LIVE</*" $html] ||
        [string match "*LIVE \"*" $html] ||
        [string first ">LIVE<" $html] != -1
    }]
    dict set indicators liveBadge $liveBadge
    
    # Check 3: Red border around profile image (basic CSS class detection)
    set hasLiveBorder false
    set profilePatterns {
        "*avatar*border*red*"
        "*borderColor*255*"
        "*boxShadow*255*"
        "*outlineColor*255*"
        "*fe2c55*"
        "*#fe2c*"
    }
    
    foreach pattern $profilePatterns {
        if {[string match $pattern $html]} {
            set hasLiveBorder true
            break
        }
    }
    dict set indicators liveBorder $hasLiveBorder
    
    # Check 4: Live link
    set hasLiveLink [string match "*href*\"*/live\"*" $html]
    dict set indicators liveLink $hasLiveLink
    
    # Check 5: Live indicator classes
    set liveIndicator [expr {
        [string match "*live-indicator*" $html] ||
        [string match "*LiveBadge*" $html]
    }]
    dict set indicators liveIndicator $liveIndicator
    
    # Determine if live
    set isLive [expr {
        $liveIcon || $liveBadge || $hasLiveBorder || $hasLiveLink || $liveIndicator
    }]
    
    # Output result as JSON
    set result [dict create \
        username $username \
        isLive $isLive \
        url $url \
        timestamp [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%SZ" -gmt 1] \
        indicators $indicators \
    ]
    
    puts [json::encode $result]
    
    if {$isLive} {
        exit 0
    } else {
        exit 1
    }
}

main $argv
