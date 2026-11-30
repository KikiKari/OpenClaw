#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "259f5fb0702285e3aad8903c069d172b1d43c5acc5ea9360bea1292f3857e3d3", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "tcl"}
# gateway_transport.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

# Gateway-authenticated transport with manager-owned attempt records.
#
# An attempt is saved before submission. If its outcome is uncertain, subsequent
# calls only query the same node and attempt; they do not submit it again.

package require http 2.8.12
package require json

namespace eval gateway_transport {
    variable FAILURE_REASONS {
        provider_billing provider_authentication provider_permission
        provider_rate_limit provider_invalid_request provider_model_unavailable provider_server_error
        provider_timeout provider_transport provider_invalid_response provider_http_error
        provider_response_too_large provider_invalid_json provider_missing_fields
        provider_incomplete_finish provider_empty_content provider_usage_limit
        worker_failed worker_input_or_system worker_invalid_job worker_node_mismatch
        worker_credential_missing worker_invalid_settings worker_response_too_large worker_exit_nonzero
        worker_unavailable worker_job_already_admitted worker_capacity node_process_restarted
        worker_invalid_response source_correction_unsupported source_correction_source_hash_mismatch
        source_correction_corrected_hash_mismatch source_correction_rejected
    }

    proc failure_reason {status} {
        if {[dict exists $status reason]} {
            set reason [dict get $status reason]
            if {$reason in $::gateway_transport::FAILURE_REASONS} {
                return $reason
            }
        }
        return unspecified
    }

    proc safe_diagnostics {status} {
        set raw {}
        if {[dict exists $status diagnostics]} {
            set raw [dict get $status diagnostics]
        }
        if {![llength $raw]} {return {}}
        set result {}
        set count 0
        foreach item $raw {
            incr count
            if {$count > 48} break
            if {![dict exists $item model] || ![dict exists $item provider] || ![dict exists $item reason]} {
                continue
            }
            set model [dict get $item model]
            set provider [dict get $item provider]
            set reason [dict get $item reason]
            if {![string is ascii -strict $model] || ![regexp {^[A-Za-z0-9_.:/-]{1,160}$} $model]} continue
            if {$provider ni {openai openrouter ollama docker}} continue
            if {$reason ni $::gateway_transport::FAILURE_REASONS} continue
            set detail [dict create model $model provider $provider reason $reason]
            if {[dict exists $item http_status]} {
                set code [dict get $item http_status]
                if {[string is integer -strict $code] && $code >= 100 && $code <= 599} {
                    dict set detail http_status $code
                }
            }
            lappend result $detail
        }
        return $result
    }

    proc log_diagnostics {node status} {
        set valid_nodes {node1 node2 node3 node4 node5 node6}
        if {$node ni $valid_nodes} {return}
        foreach item [safe_diagnostics $status] {
            set model [dict get $item model]
            set provider [dict get $item provider]
            set reason [dict get $item reason]
            set http [dict get $item http_status 0]
            puts stderr "provider_detail node=$node model=$model provider=$provider reason=$reason http=$http"
        }
    }

    proc gateway_token {} {
        set token [string trim [env_get OPENCLAW_GATEWAY_TOKEN ""]]
        if {$token ne ""} {
            return $token
        }
        set config_path [env_get OPENCLAW_CONFIG_PATH ""]
        if {$config_path eq ""} {
            set home [env_get HOME]
            set config_path [file join $home .openclaw openclaw.json]
        }
        if {![file exists $config_path]} {
            return ""
        }
        if {[catch {
            set fp [open $config_path r]
            set content [read $fp]
            close $fp
            set config [json::json2dict $content]
            set token [dict get $config gateway auth token]
        }]} {
            return ""
        }
        if {[string match {${*}} $token]} {
            return ""
        }
        return [string trim $token]
    }

    # Helper to get environment variable with default
    proc env_get {var {default ""}} {
        if {[info exists ::env($var)]} {
            return $::env($var)
        }
        return $default
    }

    # Class GatewayTransport
    oo::class create GatewayTransport {
        variable state save url token timeout interval opener clock sleep

        constructor {s sv u t args} {
            array set opts {
                timeout 3900
                interval 3
                opener gateway_transport::http_opener
                clock gateway_transport::monotonic
                sleep after
            }
            array set opts $args

            # Validate URL
            if {[catch {uri::split $u} parsed]} {
                error "invalid Gateway URL"
            }
            set scheme [dict get $parsed scheme]
            set host [dict get $parsed host]
            if {$scheme ni {http https} || $host eq ""} {
                error "invalid Gateway URL"
            }
            if {$scheme eq "http" && $host ni {127.0.0.1 localhost ::1}} {
                error "unencrypted Gateway must use loopback"
            }
            if {[string trim $t] eq "" || $opts(timeout) <= 0 || $opts(interval) <= 0} {
                error "Gateway token and positive timeouts required"
            }

            set state $s
            set save $sv
            set url $u
            set token [string trim $t]
            set timeout $opts(timeout)
            set interval $opts(interval)
            set opener $opts(opener)
            set clock $opts(clock)
            set sleep $opts(sleep)
        }

        method _request {node request {device_id ""}} {
            set payload [dict create node $node request $request]
            if {$device_id ne ""} {
                dict set payload device_id $device_id
            }
            set json_payload [json::write object {*}[dict get $payload]]
            set data [encoding convertto utf-8 $json_payload]

            set http_req [http::geturl $url -query $data -headers {
                Content-Type application/json
            } -timeout 40000]
            http::wait $http_req
            set status [http::status $http_req]
            set code [http::ncode $http_req]
            set body [http::data $http_req]
            http::cleanup $http_req

            if {$status ne "ok"} {
                error "Gateway request failed" $body [list $status $code]
            }
            if {$code != 200} {
                error "Gateway request failed with HTTP $code"
            }
            if {[string length $body] > 4000000} {
                error "response too large"
            }
            if {[catch {json::json2dict $body} data]} {
                error "invalid gateway response"
            }
            if {![dict exists $data result]} {
                error "invalid gateway response"
            }
            if {$device_id ne "" && [dict exists $data device_id] && [dict get $data device_id] ne $device_id} {
                error "gateway device identity mismatch"
            }
            return [dict get $data result]
        }

        method available {} {
            set result [my _request node1 {operation availability}]
            if {![dict isdict $result]} {
                error "invalid node availability"
            }
            return $result
        }

        method _release {original entry} {
            if {[dict get $entry released 0]} {
                return
            }
            set node [dict get $original selected_node]
            set job_id [dict get $original job_id]
            set attempt_id [dict get $original attempt_id]
            set device_id [dict get $original selected_device_id]
            set op [dict create operation release job_id $job_id attempt_id $attempt_id]
            if {[catch {my _request $node $op $device_id} result]} {
                return
            }
            if {[dict isdict $result] && [dict get $result status] eq "released"} {
                set keys {job_id attempt_id selected_node target_language}
                set match 1
                foreach k $keys {
                    if {[dict get $result $k ""] ne [dict get $original $k ""]} {
                        set match 0
                        break
                    }
                }
                if {$match} {
                    dict set entry released 1
                    set state [dict replace $state auftraege [dict get $state auftraege]]
                    $save $state
                }
            }
        }

        method release_pending {} {
            set orders [dict get $state auftraege {}]
            foreach {key entry} $orders {
                if {![dict isdict $entry]} continue
                set status [dict get $entry status ""]
                if {$status ni {completed rejected failed}} continue
                if {![dict exists $entry job]} continue
                my _release [dict get $entry job] $entry
            }
        }

        method reject {job reason} {
            set sha [dict get $job source_sha256]
            set lang [dict get $job target_language]
            set key $sha:$lang
            set orders [dict get $state auftraege {}]
            if {![dict exists $orders $key]} return
            set entry [dict get $orders $key]
            if {![dict isdict $entry] || [dict get $entry status] ne "completed"} {
                return
            }
            set job_in_entry [dict get $entry job {}]
            if {![dict isdict $job_in_entry]} {
                return
            }
            if {[dict get $job_in_entry attempt_id ""] ne [dict get $job attempt_id ""]} {
                error "rejected attempt identity mismatch"
            }
            dict set entry status rejected
            dict set entry validation_error [string range $reason 0 499]
            dict set state auftraege $key $entry
            $save $state
        }

        method call {job} {
            foreach req {source_sha256 target_language selected_device_id} {
                if {![dict exists $job $req] || [dict get $job $req] eq ""} {
                    error "missing source identity"
                }
            }
            set sha [dict get $job source_sha256]
            set lang [dict get $job target_language]
            set key $sha:$lang
            dict set state auftraege [dict get $state auftraege {}]
            set orders [dict get $state auftraege]
            set entry [dict get $orders $key {}]
            set next_phase [can_retry_failed $entry [dict get $job model_phase {}]]
            set fresh 0
            if {[dict isdict $entry]} {
                set status [dict get $entry status]
                if {$status eq "rejected" || $next_phase ne ""} {
                    my _release [dict get $entry job] $entry
                    if {![dict get $entry released 0]} {
                        error "previous attempt release is unresolved"
                    }
                    set previous $entry
                    set original [dict merge $job [list attempt_id [generate_uuid]]]
                    set prev_attempts [dict get $previous previous_attempts {}]
                    set this_attempt [dict create]
                    foreach k {job_id attempt_id selected_node status model_phase validation_error} {
                        set val ""
                        switch -- $k {
                            status { set val [dict get $previous status] }
                            model_phase { set val [dict get $previous job $k ""] }
                            validation_error { set val [dict get $previous $k ""] }
                            default { set val [dict get $previous job $k ""] }
                        }
                        dict set this_attempt $k $val
                    }
                    set prev_attempts [linsert $prev_attempts end $this_attempt]
                    set entry [dict create job $original status submitted previous_attempts $prev_attempts]
                    dict set orders $key $entry
                    dict set state auftraege $orders
                    $save $state
                    set fresh 1
                }
            }
            if {$entry eq ""} {
                set original [dict merge $job [list attempt_id [generate_uuid]]]
                set entry [dict create job $original status submitted]
                dict set orders $key $entry
                dict set state auftraege $orders
                $save $state
                set fresh 1
            }
            set original [dict get $entry job]
            dict merge job $original
            if {[dict exists $entry response]} {
                my _release $original $entry
                return [dict get $entry response]
            }
            if {[dict get $entry status] eq "failed"} {
                error "attempt requires reconciliation"
            }
            set status ""
            if {$fresh} {
                set node [dict get $original selected_node]
                set device_id [dict get $original selected_device_id]
                set req [dict create operation execute job $original]
                if {[catch {my _request $node $req $device_id} status]} {
                    # The request may have been accepted. Query, never resend.
                    set status ""
                }
            }
            set deadline [expr {[my clock] + $timeout}]
            while {1} {
                if {$status eq ""} {
                    set node [dict get $original selected_node]
                    set device_id [dict get $original selected_device_id]
                    set job_id [dict get $original job_id]
                    set attempt_id [dict get $original attempt_id]
                    set req [dict create operation status job_id $job_id attempt_id $attempt_id]
                    set status [my _request $node $req $device_id]
                }
                if {![dict isdict $status]} {
                    error "attempt is not known by the node"
                }
                foreach k {job_id attempt_id selected_node target_language} {
                    if {[dict get $status $k ""] ne [dict get $original $k ""]} {
                        error "status identity mismatch"
                    }
                }
                set state [dict get $status status]
                if {$state eq "completed"} {
                    set response [dict get $status response]
                    if {![dict isdict $response] || [dict get $response status] ne "ok"} {
                        error "invalid translation result"
                    }
                    foreach k {job_id selected_node target_language} {
                        if {[dict get $response $k ""] ne [dict get $original $k ""]} {
                            error "invalid translation result"
                        }
                    }
                    if {![dict exists $response code] || ![string is ascii [dict get $response code]] || [string trim [dict get $response code]] eq ""} {
                        error "invalid translation result"
                    }
                    dict set entry response $response
                    dict set entry status completed
                    dict set orders $key $entry
                    dict set state auftraege $orders
                    $save $state
                    log_diagnostics [dict get $original selected_node] $response
                    my _release $original $entry
                    return $response
                }
                if {$state in {failed unknown}} {
                    dict set entry status $state
                    dict set entry failure_reason [failure_reason $status]
                    dict set entry diagnostics [safe_diagnostics $status]
                    if {$state eq "failed"} {
                        dict set entry failed_at [clock seconds]
                    }
                    dict set orders $key $entry
                    dict set state auftraege $orders
                    $save $state
                    log_diagnostics [dict get $original selected_node] $status
                    if {$state eq "failed"} {
                        my _release $original $entry
                    }
                    error "worker_$state:[dict get $entry failure_reason]"
                }
                if {$state ne "running" || [my clock] >= $deadline} {
                    error "attempt is unresolved"
                }
                after [expr {$interval * 1000}]
                set status ""
            }
        }
    }

    # Helper functions
    proc generate_uuid {} {
        set data [binary format H* [string repeat [format %012x [expr {int(rand()*68719476736)}]] 16]]
        set uuid [string range [string map {: ""} [exec uuidgen]] 0 35]
        return $uuid
    }

    proc monotonic {} {
        # Use clock microseconds as monotonic clock approximation
        return [expr {[clock microseconds] / 1000000.0}]
    }

    proc http_opener {req} {
        # This is a placeholder; we use http::geturl directly in _request
        return [http::geturl $req]
    }

    # Mock for can_retry_failed from model_phases (must be provided externally)
    proc can_retry_failed {entry model_phase} {
        # This is a stub. In reality, this function should be imported from model_phases.
        # Returning empty string to indicate no retry by default.
        return ""
    }
}
