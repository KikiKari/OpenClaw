#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "f8efcf4b079daab1e5e0a113e121275137bc6807e917635eaab77ab38a002e76", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "tcl"}
# check-now.js — portiert nach tcl
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

package require http
package require json

# Get username from command line or use default
if {$argc > 0} {
    set username [lindex $argv 0]
    # Remove leading @ characters
    regsub {^@+} $username {} username
} else {
    set username "example_creator"
}

# Function to get stream URL
proc getStreamUrl {username} {
    # TikTok Live API endpoint
    set url "https://www.tiktok.com/api/live/get_stream_info/?room_id=$username"
    
    # Headers to mimic a browser request
    set headers [list User-Agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"]
    
    # Make HTTP request
    if {[catch {
        set token [http::geturl $url -headers $headers]
        set status [http::status $token]
        set code [http::ncode $token]
        
        if {$status eq "ok" && $code == 200} {
            set data [http::data $token]
            http::cleanup $token
            
            # Parse JSON response
            if {[catch {set json_data [::json::json2dict $data]} parse_error]} {
                puts "ERROR: Failed to parse JSON response"
                return
            }
            
            # Check if live stream data exists
            if {[info exists json_data(data)] && [info exists json_data(data)(liveRoom)]} {
                set live_room $json_data(data)(liveRoom)
                
                if {[dict get $live_room status] == 4} {
                    # Stream is live, extract URLs
                    set stream_data [dict get $live_room streamData]
                    
                    # Extract FLV URL
                    if {[dict exists $stream_data pull_data stream_data flv] && 
                        [llength [dict get $stream_data pull_data stream_data flv]] > 0} {
                        set flv_url [dict get [lindex [dict get $stream_data pull_data stream_data flv] 0] main_url]
                        puts "FLV_URL: $flv_url"
                    } else {
                        puts "FLV_URL: NOT_FOUND"
                    }
                    
                    # Extract HLS URL
                    if {[dict exists $stream_data pull_data stream_data hls] && 
                        [llength [dict get $stream_data pull_data stream_data hls]] > 0} {
                        set hls_url [dict get [lindex [dict get $stream_data pull_data stream_data hls] 0] main_url]
                        puts "HLS_URL: $hls_url"
                    } else {
                        puts "HLS_URL: NOT_FOUND"
                    }
                    
                    # RTMP is typically not available in public API responses
                    puts "RTMP_URL: NOT_FOUND"
                } else {
                    puts "OFFLINE"
                }
            } else {
                puts "OFFLINE"
            }
        } else {
            if {[info exists token]} {
                http::cleanup $token
            }
            puts "ERROR: HTTP request failed with status $status and code $code"
        }
    } error_message]} {
        puts "ERROR: $error_message"
    }
    
    exit 0
}

# Call the function
getStreamUrl $username
