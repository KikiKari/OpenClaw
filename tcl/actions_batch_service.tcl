#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "6f5dce9b2c61b17a8ea4288000ed243aa30a0f9c137067bec8116650d32eb939", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "tcl"}
# actions_batch_service.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Gateway-side handling of authenticated Projects Actions batches.

package require sha256
package require json
package require fileutil

namespace eval actions_batch_service {
    variable SCRIPTS "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"
    variable SIGNING_KEY "/home/openclaw/.ssh/id_ed25519_openclaw_admin"

    proc request_identity {manifest} {
        # artifact_id is assigned by GitHub after the runner wrote request.json.
        set request [dict create]
        dict for {key value} $manifest {
            if {$key ne "artifact_id"} {
                dict set request $key $value
            }
        }
        set encoded [json::write object {*}$request]
        set encoded [string map {\\n \n \\t \t} $encoded]
        set encoded [encoding convertto utf-8 $encoded]
        set request_sha256 [sha256::sha256 -bin $encoded]
        set request_sha256 [binary encode hex $request_sha256]
        
        return [dict create \
            run_id [dict get $manifest run_id] \
            run_attempt [dict get $manifest run_attempt] \
            workflow_sha [dict get $manifest workflow_sha] \
            request_sha256 $request_sha256]
    }

    proc gateway_transport {} {
        variable SCRIPTS
        if {[lsearch -exact $::auto_path $SCRIPTS] == -1} {
            set ::auto_path [linsert $::auto_path 0 $SCRIPTS]
        }
        
        # Load gateway_transport module
        if {[catch {package require gateway_transport}]} {
            error "Failed to load gateway_transport module"
        }
        
        set token [gateway_transport::gateway_token]
        set url [expr {[info exists ::env(ABSTRACTIONS_GATEWAY_URL)] ? $::env(ABSTRACTIONS_GATEWAY_URL) : "http://127.0.0.1:18789/plugins/abstractions-transport"}]
        
        # Return a transport object (simulated as dict)
        return [dict create url $url token $token]
    }

    proc tick {manifest token {transport ""} {signing_key ""} {deliver_proc "github_result_outbox::deliver"}} {
        variable SIGNING_KEY
        
        if {$signing_key eq ""} {
            set signing_key $SIGNING_KEY
        }
        
        if {![dict exists $manifest runner_public_key]} {
            error "request lacks authenticated-result public key"
        }
        
        set run_id [dict get $manifest run_id]
        set attempt [dict get $manifest run_attempt]
        
        if {[github_result_outbox::queued $run_id $attempt]} {
            if {[$deliver_proc $run_id $attempt $token]} {
                return "delivered"
            } else {
                return "delivery_pending"
            }
        }
        
        if {![file exists $signing_key]} {
            error "gateway signing key unavailable"
        }
        
        if {$transport eq ""} {
            set transport [gateway_transport]
        }
        
        set records [batch_coordinator::process $manifest $token $transport]
        
        foreach record $records {
            set status [dict get $record status]
            if {$status ni {"completed" "failed"}} {
                return "running"
            }
        }
        
        foreach record $records {
            if {![dict get $record released]} {
                return "cleanup_pending"
            }
        }
        
        set payload [batch_results::build $manifest $records]
        set runner_public_key [dict get $manifest runner_public_key]
        set identity [request_identity $manifest]
        
        set envelope [secure_result_channel::seal $payload [encoding convertto ascii $runner_public_key] $identity $signing_key]
        
        set workflow_sha [dict get $manifest workflow_sha]
        github_result_outbox::put $run_id $attempt $workflow_sha $envelope
        
        if {[$deliver_proc $run_id $attempt $token]} {
            return "delivered"
        } else {
            return "delivery_pending"
        }
    }
}

# Export procedures for use as module
namespace export request_identity gateway_transport tick
