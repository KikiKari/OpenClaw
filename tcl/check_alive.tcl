#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "c66fc7b12d96ee209c9ec9d9400315345a8368b163d3236dfc1a72a17a45f271", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "tcl"}
# check_alive.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# check_alive.tcl -- One-shot TikTok room liveness check.
#
# Part of the separate browser-free tiktok-monitor component.
# Standalone tool. Tcl port of the browser-console check_alive snippet.
# Takes a numeric room_id, calls webcast/room/check_alive, prints the
# result as a flat JSON object to stdout.
#
# Self-contained: no import of tt_live.tcl, no shared helpers.
#
# Usage:
#   check_alive.tcl <room_id>
#
# Exit codes:
#   0  room is alive
#   1  room is NOT alive (offline / ended)
#   2  error: usage, validation, HTTP fetch, or parse failure
#
# stdout: one JSON object with these fields:
#   room_id     (string, as passed in)
#   alive       (bool)
#   checked_at  (UTC ISO 8601, second precision)

package require http
package require json
package require uri

# ---------------------------------------------------------------------------
# Constants -- match tt_live.tcl's values, intentionally duplicated to keep
# this tool standalone. If tt_live.tcl's constants change, mirror them here.
# ---------------------------------------------------------------------------

set REQUEST_TIMEOUT_SEC 15000 ;# milliseconds for Tcl
set TT_AID "1988"              ;# TikTok webcast app id

set USER_AGENT \
  "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 \
  (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

proc now_iso {} {
    # UTC ISO 8601 with trailing Z, second precision.
    return [clock format [clock seconds] -gmt 1 -format "%Y-%m-%dT%H:%M:%SZ"]
}

proc http_get {url} {
    # GET a URL using Tcl's http package.
    # Returns [list $status $body]
    # Returns [list 0 ""] on network/timeout errors.

    global USER_AGENT
    set token ""

    set headers [dict create \
        User-Agent $USER_AGENT \
        Accept {text/html,application/json,*/*} \
        Accept-Language {en-US,en;q=0.9} \
        Referer https://www.tiktok.com/]

    set opts [list -headers $headers -method GET -timeout $::REQUEST_TIMEOUT_SEC]

    if {[catch {
        set token [http::geturl $url {*}$opts]
        set status [http::status $token]
        set code [http::ncode $token]
        set body [http::data $token]
    } err]} {
        if {$token ne ""} { http::cleanup $token }
        return [list 0 ""]
    }

    if {$status eq "ok"} {
        http::cleanup $token
        return [list $code $body]
    } else {
        # Could be timeout or other error
        if {$token ne ""} { 
            set body [http::data $token]
            http::cleanup $token 
        }
        return [list 0 ""]
    }
}

proc check_alive {room_id} {
    # Call webcast/room/check_alive for a single room_id.
    #
    # Endpoint:
    #   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
    #
    # Response shape:
    #   { "data": [ { "alive": true, "room_id": 12345 } ], "status_code": 0, ... }
    #
    # Returns:
    #   true   if data[0].alive is truthy
    #   false  if data[0] exists and alive is falsy
    #   ""     on any failure (non-200, JSON decode error, empty data array)

    global TT_AID
    set url "https://webcast.tiktok.com/webcast/room/check_alive/?aid=${TT_AID}&room_ids=${room_id}"

    lassign [http_get $url] status body

    if {$status != 200 || $body eq ""} {
        return ""
    }

    if {[catch {
        set envelope [::json::json2dict $body]
    } err]} {
        return ""
    }

    if {![dict exists $envelope data]} {
        return ""
    }

    set items [dict get $envelope data]
    if {![llength $items]} {
        return ""
    }

    set first [lindex $items 0]
    if {$first eq "" || ![dict exists $first alive]} {
        return ""
    }

    set alive_val [dict get $first alive]
    # Convert to boolean-like value
    if {$alive_val in {true 1 yes on}} {
        return true
    } elseif {$alive_val in {false 0 no off}} {
        return false
    } else {
        # Fallback: treat non-zero as true
        return [expr {!!$alive_val}]
    }
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

proc main {argv} {
    if {[llength $argv] != 1} {
        puts stderr "usage: check_alive.tcl <room_id>"
        return 2
    }

    set room_id [string trim [lindex $argv 0]]
    if {$room_id eq "" || ![string is integer -strict $room_id]} {
        puts stderr "error: invalid room_id (must be numeric): \"$room_id\""
        return 2
    }

    set alive [check_alive $room_id]
    if {$alive eq ""} {
        puts stderr "error: failed to check room_id $room_id (HTTP, parse, or empty response)"
        return 2
    }

    # Build output dict
    set out [dict create \
        room_id $room_id \
        alive [expr {$alive ? true : false}] \
        checked_at [now_iso]]

    # Convert to JSON manually since we want specific formatting
    set json "{\n  \"room_id\": \"$room_id\",\n  \"alive\": [expr {$alive ? "true" : "false"}],\n  \"checked_at\": \"[now_iso]\"\n}"
    puts $json

    if {$alive} {
        return 0
    } else {
        return 1
    }
}

# Entry point
exit [main $argv]
