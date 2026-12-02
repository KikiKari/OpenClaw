#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "ba00bedd111140c8099c1e59aa3c227d0ec040fd0f72934842d4baa60581c0ee", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "tcl"}
# check-profile.js — portiert nach tcl
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# @deprecated Legacy implementation. Use workspace/skills/tiktok-live*/.
# Current behavior: /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md

package require http
package require tls
package require json
package require fileutil

# Enable HTTPS support
http::register https 443 [list ::tls::socket]

# Get username from command line
if {$argc != 1} {
    puts stderr "Usage: tclsh check-profile.tcl <username>"
    exit 1
}

set username [lindex $argv 0]

# Function to create a simple HTTP client simulation
proc fetch_page {url} {
    set token [http::geturl $url -timeout 30000]
    set status [http::status $token]
    if {$status eq "ok"} {
        set data [http::data $token]
        http::cleanup $token
        return $data
    } else {
        http::cleanup $token
        error "Failed to fetch page: $status"
    }
}

# Since Tcl doesn't have Playwright equivalent, we'll simulate the checks
# by fetching the TikTok profile page and doing basic pattern matching

set url "https://www.tiktok.com/@$username"

# Initialize result structure
array set result [list \
    username $username \
    isLive false \
    url $url \
    timestamp [clock format [clock seconds] -format "%Y-%m-%dT%H:%M:%SZ" -gmt 1] \
]

# Initialize indicators
array set indicators [list \
    liveIcon false \
    liveBadge false \
    liveBorder false \
    liveLink false \
    liveIndicator false \
]

# Try to fetch the page content
if {[catch {fetch_page $url} page_content]} {
    puts [json::write object error true message [json::write string $page_content]]
    exit 1
}

# Wait a bit for dynamic content (simulation)
after 2000

# Check 1: data-e2e="live-icon"
if {[string match "*data-e2e=\"live-icon\"*" $page_content]} {
    set indicators(liveIcon) true
}

# Check 2: LIVE Badge (exact text match)
if {[regexp {(?i)\bLIVE\b} $page_content]} {
    set indicators(liveBadge) true
}

# Check 3: Live border - simplified check for color references
if {[regexp {(255|fe2c55|#fe2c)} $page_content]} {
    set indicators(liveBorder) true
}

# Check 4: Live link
if {[string match "*href*live*" $page_content]} {
    set indicators(liveLink) true
}

# Check 5: Live indicator classes
if {[regexp {(live-indicator|LiveBadge)} $page_content]} {
    set indicators(liveIndicator) true
}

# Determine if live
set isLive [expr {
    $indicators(liveIcon) || 
    $indicators(liveBadge) || 
    $indicators(liveBorder) || 
    $indicators(liveLink) || 
    $indicators(liveIndicator)
}]

set result(isLive) $isLive
set result(indicators) [array get indicators]

# Convert to JSON manually since we need specific formatting
set json_output "{\n"
append json_output "  \"username\": \"$username\",\n"
append json_output "  \"isLive\": [if {$isLive} {puts -nonewline "true"} else {puts -nonewline "false"}],\n"
append json_output "  \"url\": \"$url\",\n"
append json_output "  \"timestamp\": \"$result(timestamp)\",\n"
append json_output "  \"indicators\": {\n"
append json_output "    \"liveIcon\": [if {$indicators(liveIcon)} {puts -nonewline "true"} else {puts -nonewline "false"}],\n"
append json_output "    \"liveBadge\": [if {$indicators(liveBadge)} {puts -nonewline "true"} else {puts -nonewline "false"}],\n"
append json_output "    \"liveBorder\": [if {$indicators(liveBorder)} {puts -nonewline "true"} else {puts -nonewline "false"}],\n"
append json_output "    \"liveLink\": [if {$indicators(liveLink)} {puts -nonewline "true"} else {puts -nonewline "false"}],\n"
append json_output "    \"liveIndicator\": [if {$indicators(liveIndicator)} {puts -nonewline "true"} else {puts -nonewline "false"}]\n"
append json_output "  }\n"
append json_output "}\n"

puts $json_output

# Exit with appropriate code
if {$isLive} {
    exit 0
} else {
    exit 1
}
