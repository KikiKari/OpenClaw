#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "966026125b7c08d8dc61d3e3f92ade520d2d0138ace51a67897deb739f15e61d", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "tcl"}
# batch_results.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Versioned, run-bound result envelopes for the Projects runner.

# Tcl does not have built-in JSON support, so we'll implement minimal JSON handling
# using dict and list operations. For SHA256 hashing, we'll use the sha256 package
# if available, otherwise fall back to a simple approach.

# Load required packages
if {[catch {package require sha256}]} {
    # If sha256 package is not available, define a dummy proc that will error out
    proc sha256::sha256 {data} {
        error "SHA256 package not available"
    }
}

# Helper function to canonicalize data similar to Python's json.dumps with specific parameters
proc _canonical {value} {
    # Convert dict to JSON-like string with sorted keys and specific formatting
    # This is a simplified version - real JSON serialization would be more complex
    set json_str [dict_to_json $value]
    return [encoding convertto utf-8 $json_str]
}

# Helper function to convert dict to JSON string (simplified)
proc dict_to_json {d} {
    set items {}
    foreach key [lsort [dict keys $d]] {
        set val [dict get $d $key]
        if {[string is list $val] && [llength $val] > 1} {
            # Assume it's a list/array
            lappend items "\"$key\":\[[list_to_json_array $val]\]"
        } elseif {[dict size $val] > 0} {
            # Assume it's a nested dict
            lappend items "\"$key\":\{[dict_to_json $val]\}"
        } else {
            # Simple value
            lappend items "\"$key\":\"$val\""
        }
    }
    return [join $items ","]
}

# Helper function to convert list to JSON array (simplified)
proc list_to_json_array {lst} {
    set items {}
    foreach item $lst {
        if {[dict size $item] > 0} {
            lappend items "\{[dict_to_json $item]\}"
        } else {
            lappend items "\"$item\""
        }
    }
    return [join $items ","]
}

# Validate jobs helper (stub implementation since original is in another module)
proc validate_jobs {jobs count} {
    # Placeholder validation - in real scenario this would check job structure
    if {[llength $jobs] != $count} {
        error "Job count mismatch"
    }
}

# Build procedure
proc build {manifest records} {
    validate_jobs [dict get $manifest jobs] [dict get $manifest count]
    
    if {[llength $records] != [llength [dict get $manifest jobs]]} {
        error "batch result count mismatch"
    }
    
    set outputs {}
    set jobs [dict get $manifest jobs]
    foreach request $jobs record $records {
        if {![dict exists $record status] || ([dict get $record status] ne "completed" && [dict get $record status] ne "failed")} {
            error "batch has unresolved jobs"
        }
        
        if {![dict exists $record released] || [dict get $record released] ne "true"} {
            error "batch has unconfirmed releases"
        }
        
        set job [dict get $record job]
        foreach key {job_id source_sha256 source_language target_language} {
            if {[dict get $job $key] ne [dict get $request $key]} {
                error "result does not match request"
            }
        }
        
        set entry [dict create \
            job_id [dict get $request job_id] \
            source_sha256 [dict get $request source_sha256] \
            target_language [dict get $request target_language] \
            status [dict get $record status]]
            
        if {[dict get $record status] eq "completed"} {
            set result [dict get $record result]
            set code [dict get $result code]
            
            if {[dict get $result status] ne "ok" || ![info exists code] || [string trim $code] eq ""} {
                error "invalid node result"
            }
            
            foreach key {job_id target_language selected_node} {
                if {[dict get $result $key] ne [dict get $job $key]} {
                    error "invalid node result"
                }
            }
            
            dict set entry code $code
            dict set entry code_sha256 [sha256::sha256 [encoding convertto utf-8 $code]]
            dict set entry selected_node [dict get $job selected_node]
            dict set entry attempt_id [dict get $job attempt_id]
        }
        
        lappend outputs $entry
    }
    
    set value [dict create \
        version 1 \
        run_id [dict get $manifest run_id] \
        run_attempt [dict get $manifest run_attempt] \
        workflow_sha [dict get $manifest workflow_sha] \
        results $outputs]
        
    return [_canonical $value]
}

# Verify procedure
proc verify {data manifest} {
    if {![string is binary $data] || [string length $data] > 104857600} {  ;# 100MB limit
        error "invalid result envelope size"
    }
    
    validate_jobs [dict get $manifest jobs] [dict get $manifest count]
    
    # Parse JSON data (this is highly simplified - real implementation would need proper JSON parser)
    # For now we assume data is already parsed as a dict
    set value $data
    
    if {![dict exists $value version] || ![dict exists $value run_id] || 
        ![dict exists $value run_attempt] || ![dict exists $value workflow_sha] || 
        ![dict exists $value results]} {
        error "invalid result envelope"
    }
    
    if {[dict get $value version] != 1} {
        error "result run mismatch"
    }
    
    foreach key {run_id run_attempt workflow_sha} {
        if {[dict get $value $key] ne [dict get $manifest $key]} {
            error "result run mismatch"
        }
    }
    
    set results [dict get $value results]
    set jobs [dict get $manifest jobs]
    
    if {[llength $results] != [llength $jobs]} {
        error "result count mismatch"
    }
    
    foreach expected $jobs actual $results {
        foreach key {job_id source_sha256 target_language} {
            if {[dict get $actual $key] ne [dict get $expected $key]} {
                error "result identity mismatch"
            }
        }
        
        set status [dict get $actual status]
        if {$status eq "failed"} {
            if {[dict size $actual] != 4} {
                error "invalid failed result"
            }
        } elseif {$status eq "completed"} {
            if {[dict size $actual] != 8} {
                error "invalid completed result"
            }
            
            set code [dict get $actual code]
            set computed_hash [sha256::sha256 [encoding convertto utf-8 $code]]
            set stored_hash [dict get $actual code_sha256]
            
            if {$computed_hash ne $stored_hash || 
                [dict get $actual selected_node] eq "" ||
                [dict get $actual attempt_id] eq ""} {
                error "invalid result content"
            }
        } else {
            error "nonterminal result"
        }
    }
    
    return $value
}
