#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "c7a2c62c0d1d0091737529622dba433cf79c4dd7456fc5665607b6e260c31fe2", "source_sha256": "f834c7f0b77fc283e7f0d2ec1c386facc1ecd917d407a7c24c6700b9276355e3", "target_language": "tcl"}
# check-now.js — portiert nach tcl
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# LEGACY PROTOTYPE: retained for history only.
# Use tiktok-monitor/tiktok_dispatch.py for operational checks.

package require http
package require json

# Get username from command line or use default
if {$argc > 0} {
    set username [lindex $argv 0]
} else {
    set username "example_creator"
}

# Function to get stream URL
proc getStreamUrl {username} {
    global errorCode
    
    # Create HTTP request to TikTok API
    set url "https://www.tiktok.com/api/live/detail/?aid=1988&roomID=$username&screen_width=1080&screen_height=1920&browser_language=en&browser_platform=Android&version_code=2500&device_brand=Google&device_type=Nexus&region=US"
    
    # Set headers similar to a browser request
    set headers [list User-Agent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"]
    
    # Make the HTTP request
    if {[catch {http::geturl $url -headers $headers -timeout 10000} token]} {
        puts "ERROR: $token"
        exit 0
    }
    
    # Get response
    set status [http::status $token]
    set code [http::ncode $token]
    set data [http::data $token]
    
    # Cleanup HTTP token
    http::cleanup $token
    
    # Check if request was successful
    if {$status != "ok" || $code != 200} {
        puts "ERROR: HTTP request failed with status $status and code $code"
        exit 0
    }
    
    # Try to parse JSON response
    if {[catch {::json::json2dict $data} result]} {
        puts "ERROR: Failed to parse JSON response - $result"
        exit 0
    }
    
    # Extract live status and stream URLs
    array set liveData $result
    
    # Check if room info exists and is live
    if {[info exists liveData(LiveRoomInfo)] && [dict size $liveData(LiveRoomInfo)] > 0} {
        set roomInfo $liveData(LiveRoomInfo)
        
        # Check if stream is live
        if {[dict exists $roomInfo(status)] && [dict get $roomInfo status] == 2} {
            # Stream is live, try to get URLs
            if {[dict exists $roomInfo(stream_url)]} {
                set streamUrl [dict get $roomInfo stream_url]
                
                # Parse stream URL dict
                if {[catch {::json::json2dict $streamUrl} streamDict]} {
                    puts "FLV_URL: NOT_FOUND"
                    puts "HLS_URL: NOT_FOUND" 
                    puts "RTMP_URL: NOT_FOUND"
                } else {
                    # Extract individual URLs
                    set flv_url "NOT_FOUND"
                    set hls_url "NOT_FOUND"
                    set rtmp_url "NOT_FOUND"
                    
                    if {[dict exists $streamDict(flv_pull_url)]} {
                        set flv_url [dict get $streamDict flv_pull_url]
                    }
                    if {[dict exists $streamDict(hls_pull_url)]} {
                        set hls_url [dict get $streamDict hls_pull_url]
                    }
                    if {[dict exists $streamDict(rtmp_pull_url)]} {
                        set rtmp_url [dict get $streamDict rtmp_pull_url]
                    }
                    
                    puts "FLV_URL: $flv_url"
                    puts "HLS_URL: $hls_url"
                    puts "RTMP_URL: $rtmp_url"
                }
            } else {
                puts "FLV_URL: NOT_FOUND"
                puts "HLS_URL: NOT_FOUND"
                puts "RTMP_URL: NOT_FOUND"
            }
        } else {
            puts "OFFLINE"
        }
    } else {
        # No room info found
        puts "OFFLINE"
    }
    
    exit 0
}

# Call the function
getStreamUrl $username
