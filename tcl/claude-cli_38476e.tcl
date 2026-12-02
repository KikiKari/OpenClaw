#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "c549678d33adbf4b9788fa8e0400c03e6d083748d79d31b5defba65a918cdc8c", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "tcl"}
# claude-cli.js — portiert nach tcl
# Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# claude-cli.tcl - Command-line interface for Claude AI agent
# 
# Usage:
#   tclsh claude-cli.tcl "Your question here"
#   echo "Your question" | tclsh claude-cli.tcl
#   tclsh claude-cli.tcl --file prompt.txt
# 
# Environment:
#   ANTHROPIC_API_KEY - Required API key
#   CLAUDE_MODEL      - Optional model (default: claude-haiku-4-5)

package require http
package require json
package require tls

# Set TLS options for HTTPS support
http::register https 443 [list ::tls::socket]

# Default model
set MODEL [expr {[info exists ::env(CLAUDE_MODEL)] ? $::env(CLAUDE_MODEL) : "claude-haiku-4-5"}]

proc main {} {
    global argv MODEL
    
    # Check API key
    if {![info exists ::env(ANTHROPIC_API_KEY)]} {
        puts stderr "Error: ANTHROPIC_API_KEY environment variable is required"
        exit 1
    }
    
    set api_key $::env(ANTHROPIC_API_KEY)
    
    # Parse arguments
    set prompt ""
    
    if {[lsearch -exact $argv "--file"] != -1 || [lsearch -exact $argv "-f"] != -1} {
        set file_index [lsearch -exact $argv "--file"]
        if {$file_index == -1} {
            set file_index [lsearch -exact $argv "-f"]
        }
        
        if {$file_index + 1 >= [llength $argv]} {
            puts stderr "Error: No file specified"
            exit 1
        }
        
        set file_path [lindex $argv [expr {$file_index + 1}]]
        if {[catch {open $file_path r} file_handle]} {
            puts stderr "Error: Could not read file $file_path"
            exit 1
        }
        set prompt [read $file_handle]
        close $file_handle
    } elseif {[llength $argv] > 0} {
        set prompt [join $argv " "]
    } elseif {[eof stdin] == 0} {
        # Read from stdin
        set prompt [read stdin]
    }
    
    if {[string trim $prompt] eq ""} {
        puts stderr "Error: No prompt provided"
        puts stderr "Usage: claude-cli \"your question\""
        exit 1
    }
    
    # Make API request
    if {[catch {make_api_request $api_key $MODEL $prompt} result]} {
        puts stderr "Error: $result"
        exit 1
    }
    
    puts $result
}

proc make_api_request {api_key model prompt} {
    set url "https://api.anthropic.com/v1/messages"
    
    set headers [list \
        "x-api-key: $api_key" \
        "Content-Type: application/json" \
        "anthropic-version: 2023-06-01" \
    ]
    
    set data [dict create \
        model $model \
        max_tokens 4096 \
        messages [list [dict create \
            role "user" \
            content [list [dict create type "text" text $prompt]] \
        ]] \
    ]
    
    set json_data [::json::write object {*}$data]
    
    set token [http::geturl $url -headers $headers -method POST -query $json_data]
    
    set status [http::status $token]
    set code [http::code $token]
    set body [http::data $token]
    
    http::cleanup $token
    
    if {$status != "ok"} {
        error "HTTP request failed with status: $status"
    }
    
    if {[string range $code 0 4] != "HTTP/"} {
        error "Invalid HTTP response: $code"
    }
    
    # Parse JSON response
    if {[catch {::json::json2dict $body} response_dict]} {
        error "Failed to parse JSON response: $response_dict"
    }
    
    # Extract response text
    if {![dict exists $response_dict content]} {
        error "No content in response"
    }
    
    set contents [dict get $response_dict content]
    set texts {}
    
    foreach item $contents {
        if {[dict exists $item type] && [dict get $item type] eq "text"} {
            lappend texts [dict get $item text]
        }
    }
    
    return [join $texts "\n"]
}

# Run main function
main
