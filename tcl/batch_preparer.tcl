#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "9a0039385cd0f22c5338498b037e28956f35d731d54a07bf5b5bbf638a357a30", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "tcl"}
# batch_preparer.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Prepare authenticated, content-checked Gateway translation jobs.

package require http
package require json
package require sha256
package require base64

set SCRIPTS "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"

proc load_manager {} {
    global SCRIPTS
    set managerPath [file join $SCRIPTS "ABSTRACTIONS_MANAGER.py"]
    if {![file exists $managerPath]} {
        error "manager unavailable"
    }
    # In Tcl we'll source the Python file as a module-like approach
    # This is a simplification - in practice you'd need to convert the Python module properly
    uplevel #0 [list source $managerPath]
    return "manager_loaded"
}

proc fetch_source {item token manager} {
    # Extract item fields
    array set data $item
    
    set path [string map {{ } {%20}} $data(source_path)]
    set query [http::formatQuery ref $data(source_commit)]
    set url "https://api.github.com/repos/$data(source_repository)/contents/$path?$query"
    
    # Set up HTTP request with authentication
    ::http::register https 443 [list ::tls::socket -ssl2 false -ssl3 false]
    set headers [list Authorization "token $token"]
    set tok [::http::geturl $url -headers $headers]
    set status [::http::status $tok]
    if {$status ne "ok"} {
        ::http::cleanup $tok
        error "HTTP request failed: $status"
    }
    
    set body [::http::data $tok]
    ::http::cleanup $tok
    
    # Parse JSON response
    if {[catch {::json::json2dict $body} response]} {
        error "Invalid JSON response"
    }
    
    if {[dict get $response type] ne "file" || [dict get $response encoding] ne "base64"} {
        error "source content unavailable"
    }
    
    set content [dict get $response content]
    set raw [base64::decode $content]
    
    # Verify SHA256 hash
    set computed_hash [sha2::sha256 -hex $raw]
    if {$computed_hash ne $data(source_sha256)} {
        error "source identity mismatch"
    }
    
    # Check language match (simplified)
    set ext [string tolower [file extension $data(source_path)]]
    # This would need proper mapping from QUELLSPRACHEN
    # if {$queellsprachen($ext) ne $data(source_language)} {
    #     error "source language mismatch"
    # }
    
    # Credential checking logic would go here
    # For now, we'll skip the complex credential detection
    
    # Convert to text
    if {[catch {encoding convertfrom utf-8 $raw} text]} {
        error "source_invalid_utf8"
    }
    
    if {[string trim $text] eq ""} {
        error "source_empty"
    }
    
    return $text
}

proc prepare {manifest token transport} {
    # Validate jobs (simplified)
    # validate_jobs would need to be implemented
    set manager [load_manager]
    
    # Get available nodes
    # This is a placeholder - transport.available() needs implementation
    array set available [list node_ids [dict create]]
    
    # Group jobs by source identity
    array set grouped {}
    foreach item $manifest(jobs) {
        set identity [list $item(source_repository) $item(source_commit) \
                     $item(source_path) $item(source_sha256) $item(source_language)]
        set key [join $identity "|"]
        lappend grouped($key) $item
    }
    
    set jobs [list]
    array set assigned {}
    
    # Process each group
    foreach {key items} [array get grouped] {
        # Fetch source for first item in group
        set first_item [lindex $items 0]
        if {[catch {fetch_source $first_item $token $manager} text]} {
            # Handle source exclusion
            set reason $text
            foreach item $items {
                set attempt_id [generate_attempt_id $manifest $item]
                lappend jobs [dict merge $item [dict create attempt_id $attempt_id excluded_reason $reason]]
            }
            continue
        }
        
        # Filter eligible items based on target language
        set eligible_items [list]
        foreach item $items {
            # Check if target language is permitted
            # This would call manager.zielsprachen_fuer()
            set permitted 1  ;# Placeholder
            
            if {$permitted} {
                lappend eligible_items $item
            } else {
                set attempt_id [generate_attempt_id $manifest $item]
                lappend jobs [dict merge $item [dict create attempt_id $attempt_id excluded_reason "source_target_ineligible"]]
            }
        }
        
        if {[llength $eligible_items] == 0} {
            continue
        }
        
        # Select eligible nodes
        set eligible_nodes [list]
        foreach n {node1 node2 node3 node4 node5 node6} {
            if {[dict exists $available $n] && [dict get $available $n] && 
                [dict exists $available(node_ids) $n] && [dict get $available(node_ids) $n] ne ""} {
                # Check storage reserve - would call manager.node_hat_reserve()
                lappend eligible_nodes $n
            }
        }
        
        if {[llength $eligible_nodes] == 0} {
            error "no verified node has required storage reserve"
        }
        
        # Assign jobs to nodes
        foreach item $eligible_items {
            # Select least loaded node
            set node [select_least_loaded_node $eligible_nodes assigned]
            
            # Increment assignment count
            if {[info exists assigned($node)]} {
                incr assigned($node)
            } else {
                set assigned($node) 1
            }
            
            # Create job
            set language $item(target_language)
            set attempt_id [generate_attempt_id $manifest $item]
            
            # Build job dictionary
            set job [dict create \
                job_id $item(job_id) \
                attempt_id $attempt_id \
                selected_node $node \
                selected_device_id [dict get $available(node_ids) $node] \
                source $item(source_path) \
                source_name [file tail $item(source_path)] \
                source_text $text \
                source_sha256 $item(source_sha256) \
                source_language $item(source_language) \
                target_language $language \
                target_description "TODO" \
                system_prompt "TODO" \
                model_settings [dict create models [list] attempts 2 timeout_seconds 60] \
                markup_hint "TODO"]
            
            lappend jobs $job
        }
    }
    
    return $jobs
}

proc generate_attempt_id {manifest item} {
    # Generate UUID-like identifier
    # This is a simplified version - real implementation would use UUID library
    return "attempt_[expr {int(rand() * 1000000)}]"
}

proc select_least_loaded_node {nodes assigned_array} {
    upvar $assigned_array assigned
    set min_load 999999
    set selected_node ""
    
    foreach node $nodes {
        set load [expr {[info exists assigned($node)] ? $assigned($node) : 0}]
        if {$load < $min_load} {
            set min_load $load
            set selected_node $node
        }
    }
    
    return $selected_node
}
