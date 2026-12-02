#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "cc3fa16bc67460d8799f295a509dd1aee92b586274e5e122c7cbefcd769e188b", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "tcl"}
# batch_state.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Durable gateway-side batch and per-attempt records for Actions requests.
#
# This module does not submit jobs or publish their results. A submitted attempt
# is never automatically claimed for execution again after process interruption.

package require sqlite3
package require sha256
package require json
package require observation_queue

proc initialize {db} {
    ${db} execute {CREATE TABLE IF NOT EXISTS actions_batches (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, workflow_sha TEXT NOT NULL,
        artifact_id INTEGER NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
        created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt))}
    ${db} execute {CREATE TABLE IF NOT EXISTS actions_batch_jobs (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
        attempt_id TEXT NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
        status TEXT NOT NULL, result_json TEXT, updated_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt, job_id),
        UNIQUE (attempt_id))}
    ${db} execute {CREATE TABLE IF NOT EXISTS actions_batch_releases (
        run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
        attempt_id TEXT NOT NULL, released_at INTEGER NOT NULL,
        PRIMARY KEY (run_id, run_attempt, job_id))}
}

proc canonical {value} {
    set text [json::write $value -sort true -compact true]
    set digest [sha256::sha256 -hex $text]
    return [list $text $digest]
}

proc register_batch {manifest} {
    lassign [canonical $manifest] payload digest
    set now [clock seconds]
    
    set db [observation_queue::connect]
    try {
        initialize $db
        $db execute BEGIN\ IMMEDIATE
        set row [$db execute "SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?" \
                 [dict get $manifest run_id] [dict get $manifest run_attempt]]
        if {[llength $row]} {
            if {[lindex $row 0] ne $digest} {
                error "conflicting batch for workflow attempt"
            }
            return false
        }
        $db execute "INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)" \
            [dict get $manifest run_id] [dict get $manifest run_attempt] [dict get $manifest workflow_sha] \
            [dict get $manifest artifact_id] $payload $digest $now $now
        return true
    } finally {
        $db close
    }
}

proc register_job {run_id run_attempt job} {
    if {![dict exists $job job_id] || ![dict exists $job attempt_id]} {
        error "job and attempt identity required"
    }
    lassign [canonical $job] payload digest
    set now [clock seconds]
    
    set db [observation_queue::connect]
    try {
        initialize $db
        $db execute BEGIN\ IMMEDIATE
        set batch_exists [$db execute "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?" $run_id $run_attempt]
        if {![llength $batch_exists]} {
            error "batch not registered"
        }
        set row [$db execute "SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?" \
                 $run_id $run_attempt [dict get $job job_id]]
        if {[llength $row]} {
            if {[lindex $row 0] ne $digest} {
                error "conflicting job identity"
            }
            return false
        }
        $db execute "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)" \
            $run_id $run_attempt [dict get $job job_id] [dict get $job attempt_id] $payload $digest pending $now
        return true
    } finally {
        $db close
    }
}

proc register_excluded {run_id run_attempt job} {
    set reason [dict get $job excluded_reason]
    if {$reason ni {source_contains_credentials source_too_large source_invalid_utf8 source_target_ineligible source_empty} ||
        ![dict exists $job job_id] || ![dict exists $job attempt_id]} {
        error "invalid pre-submission exclusion"
    }
    lassign [canonical $job] payload digest
    set now [clock seconds]
    
    set db [observation_queue::connect]
    try {
        initialize $db
        $db execute BEGIN\ IMMEDIATE
        set batch_exists [$db execute "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?" $run_id $run_attempt]
        if {![llength $batch_exists]} {
            error "batch not registered"
        }
        set existing [$db execute "SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?" \
                      $run_id $run_attempt [dict get $job job_id]]
        if {[llength $existing]} {
            if {$existing ne [list $digest failed]} {
                error "conflicting excluded job"
            }
        } else {
            $db execute "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)" \
                $run_id $run_attempt [dict get $job job_id] [dict get $job attempt_id] $payload $digest failed $now
        }
        $db execute "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)" \
            $run_id $run_attempt [dict get $job job_id] [dict get $job attempt_id] $now
    } finally {
        $db close
    }
}

proc claim_job {run_id run_attempt job_id} {
    set db [observation_queue::connect]
    try {
        initialize $db
        $db execute BEGIN\ IMMEDIATE
        set changed [$db execute "UPDATE actions_batch_jobs SET status='submitted', updated_at=? \
                                  WHERE run_id=? AND run_attempt=? AND job_id=? AND status='pending'" \
                     [clock seconds] $run_id $run_attempt $job_id]
        if {!$changed} {
            return {}
        }
        set row [$db execute "SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?" \
                 $run_id $run_attempt $job_id]
        return [json::read [lindex $row 0]]
    } finally {
        $db close
    }
}

proc get_job {run_id run_attempt job_id} {
    set db [observation_queue::connect]
    try {
        initialize $db
        set row [$db execute "SELECT status,request_json,result_json, \
                              EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id \
                              AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) \
                              FROM actions_batch_jobs j \
                              WHERE run_id=? AND run_attempt=? AND job_id=?" \
                  $run_id $run_attempt $job_id]
        if {![llength $row]} {
            return {}
        }
        set result_dict [dict create]
        dict set result_dict status [lindex $row 0]
        dict set result_dict job [json::read [lindex $row 1]]
        set result_json [lindex $row 2]
        if {$result_json ne "" && $result_json ne "NULL"} {
            dict set result_dict result [json::read $result_json]
        } else {
            dict set result_dict result {}
        }
        dict set result_dict released [expr {[lindex $row 3] ? true : false}]
        return $result_dict
    } finally {
        $db close
    }
}

proc record_release {run_id run_attempt job_id attempt_id} {
    set db [observation_queue::connect]
    try {
        initialize $db
        $db execute BEGIN\ IMMEDIATE
        set row [$db execute "SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?" \
                 $run_id $run_attempt $job_id]
        if {![llength $row] || [lindex $row 0] ni {completed failed} || [lindex $row 1] ne $attempt_id} {
            error "release does not match terminal attempt"
        }
        $db execute "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)" \
            $run_id $run_attempt $job_id $attempt_id [clock seconds]
    } finally {
        $db close
    }
}

proc record_outcome {args} {
    set run_id [lindex $args 0]
    set run_attempt [lindex $args 1]
    set job_id [lindex $args 2]
    set attempt_id [lindex $args 3]
    set status [lindex $args 4]
    set result [lindex $args 5]
    
    if {$status ni {completed failed unknown}} {
        error "invalid terminal status"
    }
    if {$status eq "completed" && (![dict size $result] || [dict size $result] == 0)} {
        error "completed attempt requires a result"
    }
    if {$status ne "completed" && [dict size $result] > 0} {
        error "only completed attempts have results"
    }
    
    set serialized ""
    if {[dict size $result] > 0} {
        set serialized [lindex [canonical $result] 0]
    }
    
    set db [observation_queue::connect]
    try {
        initialize $db
        $db execute BEGIN\ IMMEDIATE
        set row [$db execute "SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?" \
                 $run_id $run_attempt $job_id $attempt_id]
        if {![llength $row]} {
            error "unknown attempt"
        }
        if {[lindex $row 0] eq $status && [lindex $row 1] eq $serialized} {
            return false
        }
        if {[lindex $row 0] ni {submitted unknown} || ([lindex $row 0] eq "unknown" && $status eq "unknown")} {
            error "invalid attempt transition"
        }
        if {$status eq "completed"} {
            set original [json::read [lindex $row 2]]
            if {[dict get $result status] ne "ok" || 
                ![dict exists $result code] || 
                [string trim [dict get $result code]] eq "" ||
                [dict get $result status] ne [dict get $original status] ||
                [dict get $result code] ne [dict get $original code] ||
                [dict get $result job_id] ne [dict get $original job_id] ||
                [dict get $result selected_node] ne [dict get $original selected_node] ||
                [dict get $result target_language] ne [dict get $original target_language]} {
                error "result does not match submitted job"
            }
        }
        $db execute "UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? \
                     WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?" \
            $status $serialized [clock seconds] $run_id $run_attempt $job_id $attempt_id
        return true
    } finally {
        $db close
    }
}

proc reassign_pending {run_id run_attempt job_id node device_id} {
    if {$node eq "" || $device_id eq ""} {
        error "invalid node identity"
    }
    
    set db [observation_queue::connect]
    try {
        initialize $db
        $db execute BEGIN\ IMMEDIATE
        set row [$db execute "SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?" \
                 $run_id $run_attempt $job_id]
        if {![llength $row] || [lindex $row 0] ne "pending"} {
            return {}
        }
        set job [json::read [lindex $row 1]]
        lassign [canonical $job] _ digest
        if {$digest ne [lindex $row 2]} {
            error "persisted job integrity mismatch"
        }
        dict set job selected_node $node
        dict set job selected_device_id $device_id
        lassign [canonical $job] payload new_digest
        set changed [$db execute "UPDATE actions_batch_jobs SET request_json=?,request_sha256=?,updated_at=? \
                                   WHERE run_id=? AND run_attempt=? AND job_id=? AND status=? AND request_sha256=?" \
                     $payload $new_digest [clock seconds] $run_id $run_attempt $job_id pending [lindex $row 2]]
        if {$changed == 1} {
            return $job
        } else {
            return {}
        }
    } finally {
        $db close
    }
}
