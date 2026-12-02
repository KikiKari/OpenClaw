#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "f06f7c1163411af9eafdc4fa1615d044d347910ab1687e43cc26034e9cf8be10", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "tcl"}
# claude-cli.js — portiert nach tcl
# Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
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
#   CLAUDE_MODEL      - Optional model (default: claude-fable-5)

package require http
package require json
package require tls

# Set up HTTPS support
http::register https 443 [list ::http::socket -tls [list ::tls::socket]]

set MODEL [expr {[info exists env(CLAUDE_MODEL)] ? $env(CLAUDE_MODEL) : "claude-3-haiku-20240307"}]

proc main {} {
    global argv env MODEL
    
    # Check API key
    if {![info exists env(ANTHROPIC_API_KEY)]} {
        puts stderr "Error: ANTHROPIC_API_KEY environment variable is required"
        exit 1
    }
    
    set api_key $env(ANTHROPIC_API_KEY)
    
    # Parse arguments
    set prompt ""
    
    if {[lsearch -exact $argv "--file"] != -1 || [lsearch -exact $argv "-f"] != -1} {
        set idx [lsearch -exact $argv "--file"]
        if {$idx == -1} {
            set idx [lsearch -exact $argv "-f"]
        }
        set next_idx [expr {$idx + 1}]
        if {$next_idx >= [llength $argv]} {
            puts stderr "Error: No file specified"
            exit 1
        }
        set file_path [lindex $argv $next_idx]
        set prompt [read_file $file_path]
    } elseif {[llength $argv] > 0} {
        set prompt [join $argv " "]
    } elseif {[chan pending readable stdin] > 0} {
        # Read from stdin
        set prompt [read stdin]
    }
    
    if {[string trim $prompt] eq ""} {
        puts stderr "Error: No prompt provided"
        puts stderr "Usage: claude-cli \"your question\""
        exit 1
    }
    
    # Make API request
    if [catch {make_request $api_key $prompt} result] {
        puts stderr "Error: $result"
        exit 1
    }
    
    puts $result
}

proc read_file {file_path} {
    if [catch {open $file_path r} fh] {
        error "Could not open file '$file_path': $fh"
    }
    
    set content [read $fh]
    close $fh
    return $content
}

proc make_request {api_key prompt} {
    global MODEL
    
    set url "https://api.anthropic.com/v1/messages"
    
    set headers [list \
        "x-api-key: $api_key" \
        "Content-Type: application/json" \
        "anthropic-version: 2023-06-01" \
    ]
    
    set data [dict create \
        model $MODEL \
        max_tokens 4096 \
        messages [list [dict create \
            role "user" \
            content $prompt]]]
    
    set json_data [::json::write object {*}$data]
    
    set token [http::geturl $url -headers $headers -method POST -query $json_data]
    
    set status [http::status $token]
    set code [http::code $token]
    
    if {$status != "ok" || $code != "HTTP/1.1 200 OK"} {
        set error_msg "HTTP request failed with status '$status' and code '$code'"
        if {[http::size $token] > 0} {
            set error_body [http::data $token]
            append error_msg ": $error_body"
        }
        http::cleanup $token
        error $error_msg
    }
    
    set response_body [http::data $token]
    http::cleanup $token
    
    # Parse JSON response
    if [catch {::json::json2dict $response_body} json_dict] {
        error "Failed to parse JSON response: $json_dict"
    }
    
    # Extract text content
    set content_blocks [dict get $json_dict content]
    set texts {}
    
    foreach block $content_blocks {
        if {[dict get $block type] eq "text"} {
            lappend texts [dict get $block text]
        }
    }
    
    return [join $texts "\n"]
}

main
