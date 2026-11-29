#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "ffc92f83e774fff25b29558e73b3bd2c00c367cfb5f78904263e20663cc20729", "source_sha256": "12c3ea0e67b1e873ac253df6f3f06d5ed42b603005d56186c531d8a5b0d7f377", "target_language": "tcl"}
# gateway_transport.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# Gateway-authenticated transport with manager-owned attempt records.
#
# An attempt is saved before submission. If its outcome is uncertain, subsequent
# calls only query the same node and attempt; they do not submit it again.

package require http 2.8.12
package require json

if {![catch {package present Tcl 8.6}]} {
    http::config -useragent "Tcl http client"
}

# Custom exception type
proc throw {type message} {
    error $message $message [list $type]
}

# Check if a value is a dictionary
proc is_dict {value} {
    if {[catch {dict keys $value}]} {
        return 0
    }
    return 1
}

# Read entire file
proc read_file {path} {
    set f [open $path r]
    fconfigure $f -encoding utf-8
    set content [read $f]
    close $f
    return $content
}

# Gateway token retrieval
proc gateway_token {} {
    set token [string trim [env OPENCLAW_GATEWAY_TOKEN ""]]
    if {$token ne ""} {
        return $token
    }
    set config_path [env OPENCLAW_CONFIG_PATH ""]
    if {$config_path eq ""} {
        set home [info exists ::env(HOME) ? $::env(HOME) : ""]
        if {$home eq ""} {
            return ""
        }
        set config_path [file join $home .openclaw openclaw.json]
    }
    if {![file exists $config_path]} {
        return ""
    }
    if {[catch {
        set content [read_file $config_path]
        set config [::json::json2dict $content]
        set token [dict get $config gateway auth token]
    }]} {
        return ""
    }
    if {![string is string $token] || [string match {\$\{*} $token]} {
        return ""
    }
    return [string trim $token]
}

# Class GatewayTransport
oo::class create GatewayTransport {
    variable state save url token timeout interval opener clock sleep

    constructor {state_var save_proc url_val token_val args} {
        array set opts {
            -timeout 3900
            -interval 3
            -opener http::geturl
            -clock ::clock milliseconds
            -sleep ::after
        }
        array set opts $args

        if {$opts(-timeout) <= 0 || $opts(-interval) <= 0} {
            error "Gateway token and positive timeouts required"
        }

        set state [uplevel 1 [list namespace eval {} [list ::set $state_var]]]
        set save $save_proc
        set url $url_val
        set token [string trim $token_val]

        # Parse URL
        if {[catch {uri::split $url} parsed]} {
            error "invalid Gateway URL"
        }
        set scheme [dict get $parsed scheme]
        set hostname [dict get $parsed host]
        if {$scheme ni {http https} || $hostname eq ""} {
            error "invalid Gateway URL"
        }
        if {$scheme eq "http" && $hostname ni {127.0.0.1 localhost ::1}} {
            error "unencrypted Gateway must use loopback"
        }

        set timeout $opts(-timeout)
        set interval $opts(-interval)
        set opener $opts(-opener)
        set clock $opts(-clock)
        set sleep $opts(-sleep)
    }

    method _request {node request {device_id ""}} {
        set payload [dict create node $node request $request]
        if {$device_id ne ""} {
            dict set payload device_id $device_id
        }
        set json_payload [::json::write object {*}$payload]
        set payload_bytes [encoding convertto utf-8 $json_payload]

        set req_headers [list \
            "Authorization" "Bearer $token" \
            "Content-Type" "application/json" \
        ]

        set http_config [http::config]
        http::config -timeout 40000
        if {$node eq "node4"} {
            http::config -timeout 150000
        }

        set result ""
        if {[catch {
            set token [$opener $url -query $payload_bytes -headers $req_headers -method POST]
            if {[http::ncode $token] >= 300} {
                http::cleanup $token
                throw TransportUnresolved "Gateway request failed"
            }
            set result [http::data $token]
            http::cleanup $token
        } err]} {
            http::config $http_config
            throw TransportUnresolved "Gateway request failed" $err
        }
        http::config $http_config

        if {[string length $result] > 4000000} {
            error "response too large"
        }

        if {[catch {::json::json2dict $result} data]} {
            throw TransportUnresolved "Gateway request failed"
        }

        if {![is_dict $data] || ![dict exists $data result]} {
            throw TransportUnresolved "invalid gateway response"
        }

        if {$device_id ne ""} {
            if {![dict exists $data device_id] || [dict get $data device_id] ne $device_id} {
                throw TransportUnresolved "gateway device identity mismatch"
            }
        }

        return [dict get $data result]
    }

    method available {} {
        set result [$self _request node1 [dict create operation availability]]
        if {![is_dict $result]} {
            throw TransportUnresolved "invalid node availability"
        }
        return $result
    }

    method _release {original entry} {
        if {[dict get $entry released] eq "true"} {
            return
        }
        set result ""
        if {[catch {$self _request [dict get $original selected_node] \
            [dict create operation release \
                job_id [dict get $original job_id] \
                attempt_id [dict get $original attempt_id]] \
            [dict get $original selected_device_id]} result]} {
            return
        }
        if {[is_dict $result] && [dict get $result status] eq "released" &&
            [dict get $result job_id] eq [dict get $original job_id] &&
            [dict get $result attempt_id] eq [dict get $original attempt_id] &&
            [dict get $result selected_node] eq [dict get $original selected_node] &&
            [dict get $result target_language] eq [dict get $original target_language]} {
            dict set entry released true
            uplevel 1 [list $save $state]
        }
    }

    method release_pending {} {
        if {![dict exists $state auftraege]} {
            return
        }
        set orders [dict get $state auftraege]
        foreach {key entry} $orders {
            if {[is_dict $entry] &&
                [dict get $entry status] in {completed rejected failed} &&
                [is_dict [dict get $entry job]]} {
                $self _release [dict get $entry job] $entry
            }
        }
    }

    method reject {job reason} {
        set key [dict get $job source_sha256]:[dict get $job target_language]
        if {![dict exists $state auftraege]} {
            return
        }
        set orders [dict get $state auftraege]
        if {![dict exists $orders $key]} {
            return
        }
        set entry [dict get $orders $key]
        if {![is_dict $entry] || [dict get $entry status] ne "completed"} {
            return
        }
        set job_in_entry [dict get $entry job]
        if {[dict get $job_in_entry attempt_id] ne [dict get $job attempt_id ""]} {
            throw TransportUnresolved "rejected attempt identity mismatch"
        }
        dict set entry status "rejected"
        dict set entry validation_error [string range $reason 0 499]
        dict set orders $key $entry
        dict set state auftraege $orders
        uplevel 1 [list $save $state]
    }

    method call {job} {
        foreach req {source_sha256 target_language selected_device_id} {
            if {![dict exists $job $req] || [dict get $job $req] eq ""} {
                error "missing source identity"
            }
        }
        set key [dict get $job source_sha256]:[dict get $job target_language]
        dict set state auftraege [dict create]
        set orders [dict get $state auftraege]
        set entry [dict get $orders $key ""]

        set fresh false
        if {[is_dict $entry] && [dict get $entry status] eq "rejected"} {
            $self _release [dict get $entry job] $entry
            if {![dict get $entry released]} {
                throw TransportUnresolved "rejected attempt release is unresolved"
            }
            set previous $entry
            set original [dict create]
            foreach {k v} $job {
                dict set original $k $v
            }
            dict set original attempt_id [::uuid::generate]
            set prev_attempts [dict get $previous previous_attempts [list]]
            set prev_item [dict create]
            foreach k {job_id attempt_id selected_node} {
                dict set prev_item $k [dict get $previous "job" $k ""]
            }
            if {[dict exists $previous validation_error]} {
                dict set prev_item validation_error [dict get $previous validation_error]
            }
            lappend prev_attempts $prev_item
            set entry [dict create \
                job $original \
                status "submitted" \
                previous_attempts $prev_attempts]
            dict set orders $key $entry
            dict set state auftraege $orders
            uplevel 1 [list $save $state]
            set fresh true
        } elseif {$entry eq ""} {
            set original [dict create]
            foreach {k v} $job {
                dict set original $k $v
            }
            dict set original attempt_id [::uuid::generate]
            set entry [dict create job $original status submitted]
            dict set orders $key $entry
            dict set state auftraege $orders
            uplevel 1 [list $save $state]
            set fresh true
        }

        set original [dict get $entry job]
        foreach {k v} $original {
            dict set job $k $v
        }

        if {[dict exists $entry response]} {
            $self _release $original $entry
            return [dict get $entry response]
        }

        if {[dict get $entry status] eq "failed"} {
            throw TransportUnresolved "attempt requires reconciliation"
        }

        set status ""
        if {$fresh} {
            if {[catch {$self _request [dict get $original selected_node] \
                [dict create operation execute job $original] \
                [dict get $original selected_device_id]} result]} {
                # The request may have been accepted. Query, never resend.
            } else {
                set status $result
            }
        }

        set deadline [expr {[$clock] + $timeout * 1000}]
        while {1} {
            if {$status eq ""} {
                set status [$self _request [dict get $original selected_node] \
                    [dict create operation status \
                        job_id [dict get $original job_id] \
                        attempt_id [dict get $original attempt_id]] \
                    [dict get $original selected_device_id]]
            }

            if {![is_dict $status]} {
                throw TransportUnresolved "attempt is not known by the node"
            }

            foreach k {job_id attempt_id selected_node target_language} {
                if {[dict get $status $k ""] ne [dict get $original $k]} {
                    throw TransportUnresolved "status identity mismatch"
                }
            }

            set state_val [dict get $status status]
            if {$state_val eq "completed"} {
                set response [dict get $status response]
                if {![is_dict $response] ||
                    [dict get $response status] ne "ok" ||
                    [dict get $response job_id] ne [dict get $original job_id] ||
                    [dict get $response selected_node] ne [dict get $original selected_node] ||
                    [dict get $response target_language] ne [dict get $original target_language] ||
                    ![dict exists $response code] ||
                    ![string is string [dict get $response code]] ||
                    [string trim [dict get $response code]] eq ""} {
                    throw TransportUnresolved "invalid translation result"
                }
                dict set entry response $response
                dict set entry status "completed"
                dict set orders $key $entry
                dict set state auftraege $orders
                uplevel 1 [list $save $state]
                $self _release $original $entry
                return $response
            }

            if {$state_val in {failed unknown}} {
                dict set entry status $state_val
                dict set orders $key $entry
                dict set state auftraege $orders
                uplevel 1 [list $save $state]
                if {$state_val eq "failed"} {
                    $self _release $original $entry
                }
                throw TransportUnresolved "attempt requires reconciliation"
            }

            if {$state_val ne "running" || [$clock] >= $deadline} {
                throw TransportUnresolved "attempt is unresolved"
            }

            $sleep [expr {$interval * 1000}]
            set status ""
        }
    }
}
