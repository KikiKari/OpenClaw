#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "aead94e9765a3e48928e36750f01b51d3d33dce531aacc60bb4d568c7237ca72", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "tcl"}
# translation_worker.py — portiert nach tcl
# Quelle: python, workspace@local:plugins/abstractions-transport/translation_worker.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# Experimental JSON/stdin translation worker; not the historical runner.
# 
# The launcher must execute this process on the authorized node. --node is an
# operator configuration check, not cryptographic proof of execution location.

package require http
package require json
package require json::write

namespace eval ::translation_worker {
    variable API_URL "https://openrouter.ai/api/v1/chat/completions"
    variable MODELS [list \
        "qwen/qwen3-coder" "deepseek/deepseek-chat-v3.1" "z-ai/glm-4.6" \
        "mistralai/codestral-2508" "qwen/qwen-2.5-coder-32b-instruct"]
    variable ATTEMPTS 3
    variable MODEL_TIMEOUT 240
    variable MAX_REQUEST_BYTES 1048576
    variable MAX_RESPONSE_BYTES 1048576
    
    proc TranslationFailure {category} {
        return "TranslationFailure:$category"
    }
    
    proc translate {job node api_key} {
        # Validate job structure
        if {[catch {dict get $job}]} {
            error [TranslationFailure "worker_invalid_job"]
        }
        
        foreach key [concat $::reconstructed_transport::IDENTITY $::reconstructed_transport::INPUTS] {
            if {![dict exists $job $key] || ![string trim [dict get $job $key]]} {
                error [TranslationFailure "worker_invalid_job"]
            }
        }
        
        if {[dict get $job "selected_node"] ne $node} {
            error [TranslationFailure "worker_node_mismatch"]
        }
        
        set hint ""
        if {[dict exists $job "markup_hint"]} {
            set hint [dict get $job "markup_hint"]
            if {![string is string $hint]} {
                error [TranslationFailure "worker_invalid_job"]
            }
        }
        
        set prompt "Portiere die folgende Datei [dict get $job source_name] von [dict get $job source_language] nach [dict get $job target_description].\n"
        if {$hint ne ""} {
            append prompt "$hint\n"
        }
        append prompt "\n----- Beginn [dict get $job source_name] -----\n[dict get $job source_text]\n----- Ende [dict get $job source_name] -----"
        
        # Handle model settings
        set settings [dict get $job "model_settings"]
        if {$settings eq ""} {
            set override [get_env_var "ABSTRACTIONS_MODELL" ""]
            if {$override ne ""} {
                set models [list $override]
            } else {
                set models $::translation_worker::MODELS
            }
            set attempts $::translation_worker::ATTEMPTS
            set model_timeout $::translation_worker::MODEL_TIMEOUT
        } else {
            if {![dict exists $settings "models"] || ![dict exists $settings "attempts"] || ![dict exists $settings "timeout_seconds"]} {
                error [TranslationFailure "worker_invalid_settings"]
            }
            
            set models [dict get $settings "models"]
            set attempts [dict get $settings "attempts"]
            set model_timeout [dict get $settings "timeout_seconds"]
            
            # Validate settings
            if {![llength $models] || [llength $models] > 16} {
                error [TranslationFailure "worker_invalid_settings"]
            }
            foreach model $models {
                if {![string trim $model]} {
                    error [TranslationFailure "worker_invalid_settings"]
                }
            }
            if {$attempts < 1 || $attempts > 3} {
                error [TranslationFailure "worker_invalid_settings"]
            }
            if {$model_timeout < 1 || $model_timeout > $::translation_worker::MODEL_TIMEOUT} {
                error [TranslationFailure "worker_invalid_settings"]
            }
        }
        
        set failures [dict create]
        
        foreach model $models {
            lassign [resolve_model $model $api_key] url provider_model credential provider
            
            # Skip providers without credentials
            if {($provider eq "openai" || $provider eq "openrouter") && $credential eq ""} {
                dict set failures "provider_authentication" 1
                continue
            }
            
            for {set attempt 1} {$attempt <= $attempts} {incr attempt} {
                set payload [dict create \
                    model $provider_model \
                    messages [list \
                        [dict create role system content [dict get $job "system_prompt"]] \
                        [dict create role user content $prompt]] \
                    temperature 0.1 \
                    max_tokens 8000]
                
                set headers [dict create Content-Type application/json]
                if {$credential ne "" && ($provider eq "openai" || $provider eq "openrouter")} {
                    dict set headers Authorization "Bearer $credential"
                }
                if {$provider eq "openrouter"} {
                    dict set headers HTTP-Referer "https://github.com/KikiKari/Projects"
                    dict set headers X-Title "Abstractions Manager"
                }
                
                set json_payload [::json::write object {*}[dict get $payload]]
                set token ""
                
                if {[catch {
                    set token [http::geturl $url -headers $headers -query $json_payload -timeout [expr {$model_timeout * 1000}]]
                    set status [http::status $token]
                    set ncode [http::ncode $token]
                    
                    if {$status eq "timeout"} {
                        error "timeout"
                    } elseif {$status ne "ok"} {
                        error "http_error"
                    }
                    
                    set raw [http::data $token]
                    if {[string length $raw] > $::translation_worker::MAX_RESPONSE_BYTES} {
                        error [TranslationFailure "provider_response_too_large"]
                    }
                    
                    if {[catch {::json::json2dict $raw} document]} {
                        error [TranslationFailure "provider_invalid_json"]
                    }
                    
                    if {![dict exists $document "choices"] || [llength [dict get $document "choices"]] < 1} {
                        error [TranslationFailure "provider_missing_fields"]
                    }
                    
                    set choice [lindex [dict get $document "choices"] 0]
                    if {![dict exists $choice "message"] || ![dict exists $choice "finish_reason"]} {
                        error [TranslationFailure "provider_missing_fields"]
                    }
                    
                    set message [dict get $choice "message"]
                    if {![dict exists $message "content"]} {
                        error [TranslationFailure "provider_missing_fields"]
                    }
                    
                    set code [dict get $message "content"]
                    set finish [dict get $choice "finish_reason"]
                    
                    if {$finish ne "stop"} {
                        error [TranslationFailure "provider_incomplete_finish"]
                    }
                    if {![string trim $code]} {
                        error [TranslationFailure "provider_empty_content"]
                    }
                    
                    # Build successful response
                    set result [dict create]
                    foreach key $::reconstructed_transport::IDENTITY {
                        dict set result $key [dict get $job $key]
                    }
                    dict set result status ok
                    dict set result code $code
                    return $result
                    
                } err]} {
                    # Handle different error types
                    if {[string match "TranslationFailure:*" $err]} {
                        set category [string range $err 19 end]
                        dict set failures $category 1
                    } elseif {$err eq "timeout"} {
                        dict set failures "provider_timeout" 1
                    } elseif {$err eq "http_error"} {
                        # Try to read error details
                        set error_code $ncode
                        set error_message ""
                        if {$token ne ""} {
                            set error_message [string tolower [http::data $token]]
                        }
                        
                        if {[string first "usage limit exceeded" $error_message] != -1} {
                            dict set failures "provider_usage_limit" 1
                        }
                        
                        switch $error_code {
                            400 { dict set failures "provider_invalid_request" 1 }
                            401 { dict set failures "provider_authentication" 1 }
                            402 { dict set failures "provider_billing" 1 }
                            403 { dict set failures "provider_permission" 1 }
                            404 { dict set failures "provider_model_unavailable" 1 }
                            429 { dict set failures "provider_rate_limit" 1 }
                            default {
                                if {$error_code >= 500} {
                                    dict set failures "provider_server_error" 1
                                } else {
                                    dict set failures "provider_http_error" 1
                                }
                            }
                        }
                        
                        # Break for fatal errors
                        if {$error_code in {400 401 402 404}} {
                            break
                        }
                    } else {
                        dict set failures "provider_invalid_response" 1
                    }
                    
                    # Clean up token
                    if {$token ne ""} {
                        http::cleanup $token
                    }
                }
                
                # Exponential backoff sleep
                set sleep_time [expr {min(pow(2, $attempt), 20)}]
                after [expr {int($sleep_time * 1000)}]
            }
        }
        
        # Determine final error based on precedence
        set precedence [list \
            "provider_usage_limit" "provider_billing" "provider_authentication" \
            "provider_permission" "provider_rate_limit" "provider_invalid_request" \
            "provider_model_unavailable" "provider_server_error" "provider_timeout" \
            "provider_transport" "provider_response_too_large" "provider_invalid_json" \
            "provider_missing_fields" "provider_incomplete_finish" "provider_empty_content" \
            "provider_invalid_response" "provider_http_error"]
        
        foreach name $precedence {
            if {[dict exists $failures $name]} {
                error [TranslationFailure $name]
            }
        }
        
        error [TranslationFailure "worker_failed"]
    }
    
    proc load_provider_environment {{path ""}} {
        if {$path eq ""} {
            set state_dir [get_env_var "OPENCLAW_STATE_DIR" ""]
            if {$state_dir eq ""} {
                if {$::tcl_platform(platform) eq "windows"} {
                    set home_dir [get_env_var "USERPROFILE" [pwd]]
                } else {
                    set home_dir [get_env_var "HOME" [pwd]]
                }
                set state_dir [file join $home_dir ".openclaw"]
            }
            set path [file join $state_dir ".env"]
        }
        
        if {![file exists $path]} {
            return
        }
        
        set allowed [list "OPENROUTER_API_KEY" "OPENAI_API_KEY" "OLLAMA_API_KEY" \
            "ABSTRACTIONS_LOCAL_PROVIDER" "ABSTRACTIONS_LOCAL_API_BASE"]
        
        if {[catch {open $path r} fh]} {
            return
        }
        
        while {[gets $fh line] >= 0} {
            # Skip comments and empty lines
            if {[regexp {^\s*#} $line] || [string trim $line] eq ""} {
                continue
            }
            
            # Parse key=value pairs
            if {[regexp {^([^=]+)=(.*)$} $line -> key value]} {
                if {$key in $allowed && $value ne ""} {
                    if {![info exists ::env($key)] || $::env($key) eq ""} {
                        set ::env($key) $value
                    }
                }
            }
        }
        close $fh
    }
    
    proc get_env_var {name default} {
        if {[info exists ::env($name)]} {
            return $::env($name)
        } else {
            return $default
        }
    }
    
    proc main {} {
        # Parse command line arguments
        set node ""
        for {set i 0} {$i < $::argc} {incr i} {
            set arg [lindex $::argv $i]
            if {$arg eq "--node" && $i+1 < $::argc} {
                set node [lindex $::argv [expr {$i+1}]]
                incr i
                break
            }
        }
        
        if {$node eq ""} {
            puts stderr "Missing required --node argument"
            return 1
        }
        
        # Load environment
        if {$node eq "node5" && $::tcl_platform(platform) eq "windows" && [get_env_var "LOCALAPPDATA" ""] ne ""} {
            set appdata [get_env_var "LOCALAPPDATA" ""]
            load_provider_environment [file join $appdata "OpenClawNode5Abstractions" ".env"]
        } else {
            load_provider_environment
        }
        
        # Read input
        set raw [read stdin $::translation_worker::MAX_REQUEST_BYTES]
        if {[string length $raw] > $::translation_worker::MAX_REQUEST_BYTES} {
            set reason "worker_input_or_system"
        } else {
            if {[catch {::json::json2dict $raw} job]} {
                set reason "worker_input_or_system"
            } else {
                set api_key [get_env_var "OPENROUTER_API_KEY" ""]
                if {[catch {translate $job $node $api_key} response]} {
                    if {[string match "TranslationFailure:*" $response]} {
                        set reason [string range $response 19 end]
                    } else {
                        set reason "worker_input_or_system"
                    }
                } else {
                    dict set response diagnostic_contract "provider-errors-v2"
                    set encoded [::json::write object {*}[dict get $response]]
                    if {[string length $encoded] > $::translation_worker::MAX_RESPONSE_BYTES} {
                        set reason "worker_input_or_system"
                    } else {
                        puts "$encoded\n"
                        return 0
                    }
                }
            }
        }
        
        # Output error response
        set error_response [::json::write object status error reason $reason diagnostic_contract "provider-errors-v2"]
        puts $error_response
        return 1
    }
}

# Simulate imported modules
namespace eval ::reconstructed_transport {
    variable IDENTITY [list "id" "source_name" "source_language" "target_description"]
    variable INPUTS [list "source_text" "system_prompt" "selected_node"]
    variable MAX_REQUEST_BYTES 1048576
    variable MAX_RESPONSE_BYTES 1048576
}

proc resolve_model {model api_key} {
    # This would be implemented based on your model resolution logic
    # For now returning dummy values
    return [list "https://openrouter.ai/api/v1/chat/completions" $model $api_key "openrouter"]
}

# Run main if script is executed directly
if {[info script] eq $::argv0} {
    exit [::translation_worker::main]
}
