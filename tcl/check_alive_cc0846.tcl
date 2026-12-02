#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "1baa67a405d34d24a6e4cefbdf10f954d362728390859488268be16b29c48182", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "tcl"}
# check_alive.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# check_alive.tcl -- One-shot TikTok room liveness check.
#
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
package require json::write

# ---------------------------------------------------------------------------
# Constants -- match tt_live.tcl's values, intentionally duplicated to keep
# this tool standalone. If tt_live.tcl's constants change, mirror them here.
# ---------------------------------------------------------------------------

set REQUEST_TIMEOUT_MSEC 15000
set TT_AID "1988" ;# TikTok webcast app id

set USER_AGENT \
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

proc now_iso {} {
    # UTC ISO 8601 with trailing Z, second precision.
    return [clock format [clock seconds] -gmt 1 -format "%Y-%m-%dT%H:%M:%SZ"]
}

proc http_get {url} {
    # GET a URL via Tcl http package. Returns [list $status $body].
    # Returns [list 0 ""] on URL/network/timeout errors.

    global USER_AGENT

    set headers [list \
        User-Agent $USER_AGENT \
        Accept "text/html,application/json,*/*" \
        Accept-Language "en-US,en;q=0.9" \
        Referer "https://www.tiktok.com/" \
    ]

    set token ""
    if {[catch {
        set token [http::geturl $url -headers $headers -timeout $::REQUEST_TIMEOUT_MSEC]
        set status [http::status $token]
        set code [http::ncode $token]
        set body [http::data $token]
    } err]} {
        if {$token ne ""} {
            http::cleanup $token
        }
        return [list 0 ""]
    }

    http::cleanup $token

    if {$status eq "ok"} {
        return [list $code $body]
    } else {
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
    #   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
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
        set envelope [json::json2dict $body]
    } err]} {
        return ""
    }

    set items [dict get $envelope data]
    if {[llength $items] == 0} {
        return ""
    }

    set first [lindex $items 0]
    if {$first eq ""} {
        return ""
    }

    if {[dict exists $first alive]} {
        set alive_val [dict get $first alive]
        if {$alive_val} {
            return true
        } else {
            return false
        }
    } else {
        return ""
    }
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

proc main {argv} {
    if {[llength $argv] != 2} {
        puts stderr "usage: check_alive.tcl <room_id>"
        return 2
    }

    set room_id [string trim [lindex $argv 1]]
    if {$room_id eq "" || ![string is digit $room_id]} {
        puts stderr "error: invalid room_id (must be numeric): \"$room_id\""
        return 2
    }

    set alive [check_alive $room_id]
    if {$alive eq ""} {
        puts stderr "error: failed to check room_id $room_id (HTTP, parse, or empty response)"
        return 2
    }

    set out [dict create \
        room_id $room_id \
        alive [expr {$alive ? "true" : "false"}] \
        checked_at [now_iso] \
    ]

    puts [json::write indented $out]
    if {$alive} {
        return 0
    } else {
        return 1
    }
}

exit [main $argv]
