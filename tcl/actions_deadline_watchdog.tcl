#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "06277773689a8bfd109b1e4a203fdf7249e4e1b3816cf0bb6be0f3badcfee9d9", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "tcl"}
# actions_deadline_watchdog.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Cancel only over-age Projects abstraction runs, including queued runs.

package require http
package require json
package require sqlite3

set BASE {https://api.github.com/repos/KikiKari/Projects/actions}
set WORKFLOW {abstraktionen.yml}
set MAX_AGE_SECONDS [expr {5 * 60 * 60}]
set ACTIVE [list queued in_progress waiting pending]

# Set up logging
proc log {level message args} {
    set timestamp [clock format [clock seconds] -format "%Y-%m-%d %H:%M:%S"]
    puts "$timestamp $level $message"
}

proc log_info {message args} {
    log INFO [eval [concat [list format $message] $args]]
}

proc log_warning {message args} {
    log WARNING [eval [concat [list format $message] $args]]
}

proc log_error {message args} {
    log ERROR [eval [concat [list format $message] $args]]
}

proc request_json {url token {method GET}} {
    set headers [list Authorization "Bearer $token" Accept "application/vnd.github+json" User-Agent "openclaw-actions-deadline-watchdog"]
    
    set tok [http::geturl $url -headers $headers -method $method -timeout 20000]
    set ncode [http::ncode $tok]
    set data [http::data $tok]
    http::cleanup $tok
    
    if {$ncode != 200 && $method eq "GET"} {
        error "HTTP Error: $ncode"
    }
    
    if {[string length $data] > 2000000} {
        error "response_too_large"
    }
    
    if {$data eq ""} {
        return [dict create]
    }
    
    return [::json::json2dict $data]
}

proc parse_iso_datetime {iso_string} {
    # Remove Z and replace with +00:00 for proper parsing
    set iso_string [string map {Z +00:00} $iso_string]
    return [clock scan $iso_string -format "%Y-%m-%dT%H:%M:%S%z"]
}

proc calculate_age_seconds {start_time end_time} {
    return [expr {$end_time - $start_time}]
}

proc poll {token {now ""} {request_proc request_json}} {
    if {$token eq ""} {
        error "github_credential_missing"
    }
    
    if {$now eq ""} {
        set now [clock seconds]
    }
    
    set seen [dict create]
    set outcomes [list]
    
    foreach status $::ACTIVE {
        for {set page 1} {$page <= 100} {incr page} {
            set url "${::BASE}/workflows/${::WORKFLOW}/runs?status=${status}&per_page=100&page=${page}"
            if {[catch {request_json $url $token} data]} {
                error "invalid_github_response"
            }
            
            if {![dict exists $data workflow_runs]} {
                error "invalid_github_response"
            }
            
            set runs [dict get $data workflow_runs]
            if {![llength $runs]} {
                break
            }
            
            foreach run $runs {
                if {![dict exists $run id] || ![dict exists $run created_at]} {
                    continue
                }
                
                set rid [dict get $run id]
                set created [dict get $run created_at]
                
                if {![string is integer -strict $rid] || $rid in [dict keys $seen]} {
                    continue
                }
                
                dict set seen $rid 1
                
                if {[catch {parse_iso_datetime $created} started]} {
                    continue
                }
                
                set age [calculate_age_seconds $started $now]
                
                if {$age < $::MAX_AGE_SECONDS} {
                    if {$status in {queued waiting pending} && $age >= 3600} {
                        lappend outcomes [list $rid workflow_queue_wait_long]
                    }
                    
                    if {$status eq "in_progress"} {
                        set job_inspection_failed 0
                        
                        for {set job_page 1} {$job_page <= 100} {incr job_page} {
                            set job_url "${::BASE}/runs/${rid}/jobs?per_page=100&page=${job_page}"
                            
                            if {[catch {request_json $job_url $token} response]} {
                                set job_inspection_failed 1
                                break
                            }
                            
                            if {![dict exists $response jobs]} {
                                set job_inspection_failed 1
                                break
                            }
                            
                            set jobs [dict get $response jobs]
                            
                            foreach job $jobs {
                                if {![dict exists $job steps]} continue
                                set steps [dict get $job steps]
                                
                                foreach step $steps {
                                    if {![dict exists $step status] || ![dict exists $step started_at]} continue
                                    set step_status [dict get $step status]
                                    set started_at [dict get $step started_at]
                                    
                                    if {$step_status ne "in_progress" || $started_at eq ""} continue
                                    
                                    if {[catch {parse_iso_datetime $started_at} when]} continue
                                    
                                    set step_age [calculate_age_seconds $when $now]
                                    
                                    if {$step_age >= 1800} {
                                        if {[dict exists $step name] && [dict get $step name] eq "Gateway-Auftrag vorbereiten"} {
                                            lappend outcomes [list $rid workflow_source_preparation_slow]
                                        } elseif {[dict exists $step name] && [dict get $step name] eq "Ergebnis empfangen und pruefen"} {
                                            lappend outcomes [list $rid workflow_gateway_result_wait_long]
                                        }
                                    }
                                }
                            }
                            
                            if {[llength $jobs] < 100} break
                        }
                        
                        if {$job_inspection_failed} {
                            lappend outcomes [list $rid watchdog_job_inspection_unavailable]
                        }
                    }
                    continue
                }
                
                # Cancel the run
                set cancel_url "${::BASE}/runs/${rid}/cancel"
                if {[catch {request_json $cancel_url $token POST} result]} {
                    set error_code [lindex [split $result :] end]
                    if {$error_code == 409} {
                        lappend outcomes [list $rid already_terminal]
                    } else {
                        lappend outcomes [list $rid cancel_failed]
                    }
                } else {
                    set status_suffix "workflow_run_age_exceeded"
                    if {$status ne "in_progress"} {
                        set status_suffix "workflow_queue_delay_exceeded"
                    }
                    lappend outcomes [list $rid $status_suffix]
                }
            }
            
            if {[llength $runs] < 100} break
        }
        
        if {$page > 100} {
            error "pagination_limit"
        }
    }
    
    return $outcomes
}

proc wake {token} {
    # Placeholder for batch wakeup functionality
    return "not_implemented"
}

proc health {component instance status} {
    # Placeholder for dependabot monitor health function
    log_info "health_report component=%s instance=%s status=%s" $component $instance $status
}

proc main {} {
    set token ""
    if {[info exists ::env(GITHUB_TOKEN)]} {
        set token $::env(GITHUB_TOKEN)
    } elseif {[info exists ::env(GH_TOKEN)]} {
        set token $::env(GH_TOKEN)
    } elseif {[info exists ::env(GH_ACCESS_TOKEN)]} {
        set token $::env(GH_ACCESS_TOKEN)
    }
    
    if {[catch {
        set outcomes [poll $token]
        foreach {rid status} $outcomes {
            log_warning "run=%d status=%s" $rid $status
            health actions_watchdog $rid $status
        }
        
        set wakeup_result [wake $token]
        log_info "batch_wakeup=%s" $wakeup_result
        health actions_watchdog global ok
    } result]} {
        set state "watchdog_unavailable"
        
        if {$result eq "github_credential_missing" || 
            ([regexp {HTTP Error: (\d+)} $result -> code] && ($code == 401 || $code == 403))} {
            set state "watchdog_github_auth_unavailable"
        } elseif {$result eq "invalid_github_response"} {
            set state "watchdog_github_response_invalid"
        } elseif {$result eq "pagination_limit"} {
            set state "watchdog_pagination_incomplete"
        }
        
        log_error "watchdog_failed state=%s type=%s" $state [lindex [split $result " "] 0]
        
        if {[catch {health actions_watchdog global $state}]} {
            log_error "watchdog_health_unavailable"
        }
        
        return 1
    }
    
    return 0
}

if {$::argv0 eq [info script]} {
    exit [main]
}
