#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "3ae5c4410e12c3cb93f698b0ef162dda5d22abe4f52c0c436d7d3e41527134c7", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "tcl"}
# translation_worker.py — portiert nach tcl
# Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# Experimental JSON/stdin translation worker; not the historical runner.
#
# The launcher must execute this process on the authorized node. --node is an
# operator configuration check, not cryptographic proof of execution location.

package require json
package require http
package require tls

set API_URL "https://openrouter.ai/api/v1/chat/completions"
set MODELS [list "qwen/qwen3-coder" "deepseek/deepseek-chat-v3.1" "z-ai/glm-4.6" \
    "mistralai/codestral-2508" "qwen/qwen-2.5-coder-32b-instruct"]
set ATTEMPTS 3
set MODEL_TIMEOUT 240
set MAX_REQUEST_BYTES 1048576
set MAX_RESPONSE_BYTES 1048576

# Initialize HTTP for TLS support
http::register https 443 [list ::tls::socket]

proc translate {job node api_key} {
    global API_URL MODELS ATTEMPTS MODEL_TIMEOUT
    
    # Validate job structure
    set identity_keys [list "id" "source_name" "source_language" "target_description" "system_prompt" "selected_node"]
    set input_keys [list "source_text"]
    
    if {[llength [array names job]] == 0} {
        error "invalid job"
    }
    
    foreach k $identity_keys $input_keys {
        if {![info exists job($k)] || ![string trim $job($k)]} {
            error "invalid job"
        }
    }
    
    if {$job(selected_node) ne $node} {
        error "job does not match configured node"
    }
    
    if {![string trim $api_key]} {
        error "OPENROUTER_API_KEY is missing"
    }
    
    set hint ""
    if {[info exists job(markup_hint)]} {
        if {![string is string $job(markup_hint)]} {
            error "invalid markup hint"
        }
        set hint $job(markup_hint)
    }
    
    set prompt "Portiere die folgende Datei $job(source_name) von $job(source_language) nach $job(target_description).\n"
    if {$hint ne ""} {
        append prompt "$hint\n"
    }
    append prompt "\n----- Beginn $job(source_name) -----\n$job(source_text)\n----- Ende $job(source_name) -----"
    
    # Handle model settings
    set models $MODELS
    set attempts $ATTEMPTS
    set model_timeout $MODEL_TIMEOUT
    
    if {[info exists job(model_settings)] && $job(model_settings) ne ""} {
        set settings $job(model_settings)
        if {[catch {json::json2dict $settings} parsed_settings]} {
            error "invalid model settings"
        }
        
        if {[info exists parsed_settings(models)]} {
            set models $parsed_settings(models)
        }
        if {[info exists parsed_settings(attempts)]} {
            set attempts $parsed_settings(attempts)
        }
        if {[info exists parsed_settings(timeout_seconds)]} {
            set model_timeout $parsed_settings(timeout_seconds)
        }
        
        # Validate settings
        if {![info exists parsed_settings(models)] || ![llength $models] || [llength $models] > 10} {
            error "invalid model settings"
        }
        foreach model $models {
            if {![string is string -strict $model] || ![string trim $model]} {
                error "invalid model settings"
            }
        }
        if {![string is integer $attempts] || $attempts < 1 || $attempts > 3} {
            error "invalid model settings"
        }
        if {![string is integer $model_timeout] || $model_timeout < 1 || $model_timeout > $MODEL_TIMEOUT} {
            error "invalid model settings"
        }
    } else {
        set env_model [getenv_safe "ABSTRACTIONS_MODELL"]
        if {$env_model ne ""} {
            set models [list $env_model]
        }
    }
    
    # Try each model
    foreach model $models {
        for {set attempt 1} {$attempt <= $attempts} {incr attempt} {
            set payload [dict create \
                model $model \
                messages [list \
                    [dict create role system content $job(system_prompt)] \
                    [dict create role user content $prompt] \
                ] \
                temperature 0.1 \
                max_tokens 8000 \
            ]
            
            set json_payload [json::dict2json $payload]
            set headers [list \
                "Authorization: Bearer [string trim $api_key]" \
                "Content-Type: application/json" \
                "HTTP-Referer: https://github.com/KikiKari/Projects" \
                "X-Title: Abstractions Manager" \
            ]
            
            if {[catch {
                set token [http::geturl $API_URL \
                    -headers $headers \
                    -query $json_payload \
                    -timeout [expr {$model_timeout * 1000}] \
                ]
                set status [http::status $token]
                set code [http::ncode $token]
                
                if {$status eq "timeout"} {
                    error "timeout"
                } elseif {$status eq "error"} {
                    error "http error"
                }
                
                set raw [http::data $token]
                http::cleanup $token
                
                if {[string length $raw] > $MAX_RESPONSE_BYTES} {
                    error "model response exceeds limit"
                }
                
                if {[catch {json::json2dict $raw} response_data]} {
                    error "invalid json response"
                }
                
                if {![dict exists $response_data choices 0]} {
                    error "missing choices in response"
                }
                
                set choice [lindex [dict get $response_data choices] 0]
                if {![dict exists $choice message content]} {
                    error "missing content in response"
                }
                
                set content [dict get $choice message content]
                set finish_reason ""
                if {[dict exists $choice finish_reason]} {
                    set finish_reason [dict get $choice finish_reason]
                }
                
                if {$finish_reason ne "stop" || ![string is string $content] || ![string trim $content]} {
                    error "model response incomplete"
                }
                
                # Build response
                set result [dict create]
                foreach key $identity_keys {
                    dict set result $key $job($key)
                }
                dict set result status ok
                dict set result code $content
                return $result
                
            } error_result]} {
                # Handle specific HTTP errors that should break the loop
                if {[info exists code] && ($code == 400 || $code == 401 || $code == 402 || $code == 404)} {
                    break
                }
                # For other errors, continue to next attempt
            }
            
            # Sleep before retry
            after [expr {min(pow(2, $attempt), 20) * 1000}]
        }
    }
    
    error "no model returned a complete response"
}

proc getenv_safe {var} {
    if {[info exists ::env($var)]} {
        return $::env($var)
    }
    return ""
}

proc main {} {
    global argc argv MAX_REQUEST_BYTES MAX_RESPONSE_BYTES
    
    # Parse arguments
    set node ""
    for {set i 0} {$i < $argc} {incr i} {
        set arg [lindex $argv $i]
        if {$arg eq "--node" && $i+1 < $argc} {
            incr i
            set node [lindex $argv $i]
        }
    }
    
    if {$node eq ""} {
        puts stderr "translation worker failed"
        return 1
    }
    
    # Read input
    set stdin_chan [chan configure stdin -buffering full -buffersize $MAX_REQUEST_BYTES]
    set raw [read stdin $MAX_REQUEST_BYTES]
    
    # Check if we hit the limit
    if {[eof stdin] == 0} {
        # There's more data, which means we exceeded the limit
        puts stderr "translation worker failed"
        return 1
    }
    
    if {[catch {
        set job_dict [json::json2dict $raw]
        
        # Convert dict to array for easier access
        array set job {}
        foreach {key value} $job_dict {
            set job($key) $value
        }
        
        set api_key [getenv_safe "OPENROUTER_API_KEY"]
        set response [translate [array get job] $node $api_key]
        
        set response_json [json::dict2json $response]
        set encoded [encoding convertto utf-8 $response_json]
        
        if {[string length $encoded] > $MAX_RESPONSE_BYTES} {
            error "response exceeds limit"
        }
        
        puts -nonewline stdout "$encoded\n"
        flush stdout
        return 0
        
    } error_result]} {
        puts stderr "translation worker failed"
        return 1
    }
}

# Run main if script is executed directly
if {!$tcl_interactive} {
    exit [main]
}
