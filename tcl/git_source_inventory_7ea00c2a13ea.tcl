#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "b0483c5895f00590d94353e8b492996dea76598ec9a3be5eabee08a432328af9", "source_sha256": "42646f32f72b1ca4e041673cd4a65a4b6611379252e110d53df9fb001a5ba6de", "target_language": "tcl"}
# git_source_inventory.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/git_source_inventory.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

# Tcl 8.6 port of git_source_inventory.py
# Git tree inventory and batched selected-blob loading.

package require Thread

proc write_private {path data} {
    set fd [open $path w]
    fconfigure $fd -translation binary
    puts -nonewline $fd $data
    close $fd
    file attributes $path -permissions 0600
}

proc snapshot {manager run_id run_attempt workflow_sha} {
    # Repository indexing function
    proc repository_index {manager source} {
        set name [dict get $source repo]
        set mirror [file join $manager(QUELLEN_DIR) "$name.git"]
        
        proc git {mirror args} {
            set cmd [list exec git -C $mirror {*}$args]
            if {[catch {eval $cmd} result]} {
                error "Git command failed: $result"
            }
            return $result
        }
        
        set refs_raw [git $mirror for-each-ref --format=%(refname:strip=2)%00%(objectname) refs/heads]
        set refs [split $refs_raw \n]
        set selected {}
        
        foreach line $refs {
            if {$line eq ""} continue
            set parts [split $line \0]
            set branch_bytes [lindex $parts 0]
            set commit [lindex $parts 1]
            
            # Convert bytes to string (approximation)
            set branch $branch_bytes
            
            set source_branches [dict get $source branches]
            if {$source_branches eq "alle" || [lsearch -exact $source_branches $branch] != -1} {
                lappend selected [list $branch $commit]
            }
        }
        
        proc branch_index {manager mirror item} {
            lassign $item branch commit
            
            proc git_tree {mirror commit} {
                set cmd [list exec git -C $mirror ls-tree -r -z --full-tree $commit]
                if {[catch {eval $cmd} result]} {
                    error "Git tree command failed: $result"
                }
                return $result
            }
            
            set entries_raw [git_tree $mirror $commit]
            set entries [split $entries_raw \0]
            set paths {}
            
            foreach entry $entries {
                if {$entry eq ""} continue
                set parts [split $entry \t]
                set meta [lindex $parts 0]
                set path [lindex $parts 1]
                
                set meta_parts [split $meta " "]
                set type [lindex $meta_parts 1]
                
                set suffix [string tolower [file extension $path]]
                if {$type eq "blob" && [info exists manager(QUELLSPRACHEN,$suffix)]} {
                    lappend paths $path
                }
            }
            
            return [list $branch [dict create commit $commit paths $paths]]
        }
        
        set pool_size 2
        set pool [tpool::create -minworkers $pool_size -maxworkers $pool_size]
        set futures {}
        
        foreach item $selected {
            lappend futures [tpool::submit $pool [list branch_index $manager $mirror $item]]
        }
        
        set branches_dict [dict create]
        foreach future $futures {
            set result [tpool::wait $pool $future]
            lassign $result branch data
            dict set branches_dict $branch $data
        }
        
        tpool::destroy $pool
        
        if {[dict size $branches_dict] == 0} {
            error "incomplete source branches"
        }
        
        set expected_branches [dict get $source branches]
        if {$expected_branches ne "alle"} {
            set actual_branches [dict keys $branches_dict]
            set missing {}
            foreach exp_br $expected_branches {
                if {[lsearch -exact $actual_branches $exp_br] == -1} {
                    lappend missing $exp_br
                }
            }
            if {[llength $missing] > 0} {
                error "incomplete source branches"
            }
        }
        
        return [list $name $branches_dict]
    }
    
    set pool_size 3
    set pool [tpool::create -minworkers $pool_size -maxworkers $pool_size]
    set futures {}
    
    foreach source $manager(QUELLEN) {
        lappend futures [tpool::submit $pool [list repository_index $manager $source]]
    }
    
    set repositories_dict [dict create]
    foreach future $futures {
        set result [tpool::wait $pool $future]
        lassign $result name branches
        dict set repositories_dict $name $branches
    }
    
    tpool::destroy $pool
    
    return [dict create version 1 run_id $run_id run_attempt $run_attempt \
            workflow_sha $workflow_sha repositories $repositories_dict]
}

proc prepare_git_sources {manager directory state priority count run_id run_attempt workflow_sha} {
    # Helper functions
    proc git {mirror args} {
        set data [dict get $args data]
        dict unset args data
        
        set cmd [list exec git -C $mirror {*}$args]
        if {$data ne ""} {
            set cmd [list echo $data |] {*}$cmd
        }
        
        if {[catch {eval $cmd} result]} {
            error "Git command failed: $result"
        }
        return $result
    }
    
    # Create directories
    file mkdir $manager(QUELLEN_DIR)
    
    proc update {manager source} {
        set repo [dict get $source repo]
        set mirror [file join $manager(QUELLEN_DIR) "$repo.git"]
        
        if {[file exists $mirror]} {
            # Update existing mirror
            if {[catch {exec git remote update --prune} result]} {
                error "$repo: Quellspiegel nicht verfuegbar"
            }
        } else {
            # Clone new mirror
            set url "https://github.com/$manager(GITHUB_BENUTZER)/$repo.git"
            if {[catch {exec git clone --mirror --filter=blob:none $url $mirror} result]} {
                error "$repo: Quellspiegel nicht verfuegbar"
            }
        }
    }
    
    # Update sources
    set pool_size 3
    set pool [tpool::create -minworkers $pool_size -maxworkers $pool_size]
    set futures {}
    
    foreach source $manager(QUELLEN) {
        lappend futures [tpool::submit $pool [list update $manager $source]]
    }
    
    foreach future $futures {
        set result [tpool::wait $pool $future]
    }
    
    tpool::destroy $pool
    
    # Get snapshot
    set index [snapshot $manager $run_id $run_attempt $workflow_sha]
    set sources {}
    
    proc list_branch {manager index_item} {
        lassign $index_item repo branch commit
        set mirror [file join $manager(QUELLEN_DIR) "$repo.git"]
        
        set cmd [list exec git -C $mirror ls-tree -r -z --full-tree $commit]
        if {[catch {eval $cmd} result]} {
            error "Git ls-tree failed: $result"
        }
        
        set records {}
        set entries [split $result \0]
        
        foreach item $entries {
            if {$item eq ""} continue
            
            set parts [split $item \t]
            set metadata [lindex $parts 0]
            set raw_path [lindex $parts 1]
            
            set meta_parts [split $metadata " "]
            set mode [lindex $meta_parts 0]
            set kind [lindex $meta_parts 1]
            set oid [lindex $meta_parts 2]
            
            if {$kind ne "blob" || ($mode ne "100644" && $mode ne "100755")} {
                continue
            }
            
            set path [string map {\\\\ /} $raw_path]
            set suffix [string tolower [file extension $path]]
            
            if {[info exists manager(QUELLSPRACHEN,$suffix)]} {
                set language $manager(QUELLSPRACHEN,$suffix)
                set excluded 0
                
                foreach pattern $manager(AUSSCHLUSS) {
                    if {[string first $pattern "/$path"] != -1} {
                        set excluded 1
                        break
                    }
                }
                
                if {!$excluded} {
                    if {![regexp {^[0-9a-f]{40}$} $oid]} {
                        error "invalid Git blob identity"
                    }
                    lappend records [list $repo $branch $commit $path $language $oid]
                }
            }
        }
        
        return $records
    }
    
    set branches {}
    dict for {repo details} [dict get $index repositories] {
        dict for {branch data} $details {
            set commit [dict get $data commit]
            lappend branches [list $repo $branch $commit]
        }
    }
    
    set pool_size 6
    set pool [tpool::create -minworkers $pool_size -maxworkers $pool_size]
    set futures {}
    
    foreach item $branches {
        lappend futures [tpool::submit $pool [list list_branch $manager $item]]
    }
    
    foreach future $futures {
        set records [tpool::wait $pool $future]
        foreach record $records {
            lappend sources $record
        }
    }
    
    tpool::destroy $pool
    
    # Group sources
    set grouped [dict create]
    foreach item $sources {
        lassign $item repo branch commit path language oid
        set origin "$repo@$branch:$path"
        
        if {![dict exists $grouped $oid]} {
            set priority_val [$manager(_prioritaet) $path $language]
            dict set grouped $oid [dict create \
                blob $oid \
                repo $repo \
                commit $commit \
                path $path \
                sprache $language \
                herkunft [list $origin] \
                prioritaet $priority_val]
        } else {
            set current [dict get $grouped $oid]
            set origins [dict get $current herkunft]
            lappend origins $origin
            dict set current herkunft $origins
            dict set grouped $oid $current
        }
    }
    
    # Sort candidates
    set rank_array [dict create high 0 medium 1 low 2]
    set candidates {}
    
    dict for {oid item} $grouped {
        set item_priority [dict get $item prioritaet]
        if {$priority eq "alle" || $item_priority eq $priority} {
            lappend candidates $item
        }
    }
    
    # Sort by priority rank and filename
    set sorted_candidates {}
    foreach item $candidates {
        set item_priority [dict get $item prioritaet]
        set rank [dict get $rank_array $item_priority]
        set filename [file tail [dict get $item path]]
        lappend sorted_candidates [list $rank $filename $item]
    }
    
    set sorted_candidates [lsort -index {0 1} $sorted_candidates]
    set candidates {}
    foreach triple $sorted_candidates {
        lappend candidates [lindex $triple 2]
    }
    
    # Handle cursor
    set cursor ""
    if {[dict exists $state auswahl_blob_cursor $priority]} {
        set cursor [dict get $state auswahl_blob_cursor $priority]
    }
    
    if {$cursor ne ""} {
        set pos -1
        set idx 0
        foreach item $candidates {
            if {[dict get $item blob] eq $cursor} {
                set pos $idx
                break
            }
            incr idx
        }
        
        if {$pos != -1} {
            set candidates [concat [lrange $candidates [expr {$pos + 1}] end] \
                           [lrange $candidates 0 $pos]]
        }
    }
    
    set selected [lrange $candidates 0 [expr {$count - 1}]]
    
    # Group by repo
    set by_repo [dict create]
    foreach item $selected {
        set repo [dict get $item repo]
        if {![dict exists $by_repo $repo]} {
            dict set by_repo $repo {}
        }
        set current_list [dict get $by_repo $repo]
        lappend current_list $item
        dict set by_repo $repo $current_list
    }
    
    proc read_blobs {manager mirror items} {
        set requested ""
        foreach item $items {
            append requested [dict get $item blob] "\n"
        }
        
        set cmd [list exec git -C $mirror cat-file --batch-check=%(objectname) %(objecttype) %(objectsize)]
        if {[catch {echo $requested | eval $cmd} checks_result]} {
            error "Git batch-check failed: $checks_result"
        }
        
        set checks [split $checks_result \n]
        if {[llength $checks] != [llength $items] + 1} {
            error "incomplete Git blob metadata"
        }
        
        set checks [lrange $checks 0 end-1]  ;# Remove empty last element
        
        set eligible {}
        set idx 0
        foreach item $items {
            set line [lindex $checks $idx]
            set fields [split $line " "]
            
            if {[llength $fields] != 3} {
                error "invalid Git blob metadata"
            }
            
            set object_name [lindex $fields 0]
            set object_type [lindex $fields 1]
            set object_size [lindex $fields 2]
            
            set expected_oid [dict get $item blob]
            if {$object_name ne $expected_oid || $object_type ne "blob"} {
                error "invalid Git blob metadata"
            }
            
            if {$object_size <= $manager(MAX_BYTES)} {
                lappend eligible [list $item $object_size]
            }
            
            incr idx
        }
        
        if {[llength $eligible] == 0} {
            return {}
        }
        
        set wanted ""
        foreach pair $eligible {
            lassign $pair item size
            append wanted [dict get $item blob] "\n"
        }
        
        set cmd [list exec git -C $mirror cat-file --batch]
        if {[catch {echo $wanted | eval $cmd} output_result]} {
            error "Git batch failed: $output_result"
        }
        
        set output_lines [split $output_result \n]
        set result {}
        set line_idx 0
        
        foreach pair $eligible {
            lassign $pair item size
            set header_line [lindex $output_lines $line_idx]
            set header [split $header_line " "]
            
            if {[llength $header] != 3} {
                error "invalid Git blob response"
            }
            
            set object_name [lindex $header 0]
            set object_type [lindex $header 1]
            set object_size [lindex $header 2]
            
            set expected_oid [dict get $item blob]
            if {$object_name ne $expected_oid || $object_type ne "blob" || $object_size != $size} {
                error "invalid Git blob response"
            }
            
            incr line_idx
            set raw_data ""
            for {set i 0} {$i < $size} {incr i} {
                if {$line_idx < [llength $output_lines]} {
                    append raw_data [lindex $output_lines $line_idx]\n
                    incr line_idx
                }
            }
            
            lappend result [list $item $raw_data]
        }
        
        return $result
    }
    
    # Load blobs
    set loaded [dict create]
    set pool_size 3
    set pool [tpool::create -minworkers $pool_size -maxworkers $pool_size]
    set futures {}
    
    dict for {repo items} $by_repo {
        set mirror [file join $manager(QUELLEN_DIR) "$repo.git"]
        lappend futures [tpool::submit $pool [list read_blobs $manager $mirror $items]]
    }
    
    foreach future $futures {
        set results [tpool::wait $pool $future]
        foreach result_pair $results {
            lassign $result_pair item raw
            set blob_oid [dict get $item blob]
            dict set loaded $blob_oid $raw
        }
    }
    
    tpool::destroy $pool
    
    # Create source directory
    set source_dir [file join $directory sources]
    file mkdir $source_dir
    file attributes $source_dir -permissions 0700
    
    set inventory {}
    set last_blob ""
    
    foreach item $selected {
        set blob_oid [dict get $item blob]
        set raw ""
        if {[dict exists $loaded $blob_oid]} {
            set raw [dict get $loaded $blob_oid]
        }
        
        if {$raw eq "" || [string trim $raw] eq "" || [$manager(enthaelt_zugangsdaten) $raw]} {
            continue
        }
        
        # Calculate SHA256 hash
        set temp_file [file join $source_dir "temp_[pid]"]
        set fh [open $temp_file w]
        puts -nonewline $fh $raw
        close $fh
        
        set digest [exec sha256sum $temp_file]
        set digest [lindex [split $digest " "] 0]
        file delete $temp_file
        
        set target [file join $source_dir $digest]
        if {![file exists $target]} {
            write_private $target $raw
        }
        
        set source_path [dict get $item path]
        set stem [file rootname [file tail $source_path]]
        
        lappend inventory [dict create \
            hash [string range $digest 0 15] \
            name [file tail $source_path] \
            stamm $stem \
            sprache [dict get $item sprache] \
            bytes [string length $raw] \
            pfad $target \
            herkunft [dict get $item herkunft] \
            prioritaet [dict get $item prioritaet] \
            css_only false \
            source_blob $blob_oid \
            source_repo [dict get $item repo] \
            source_commit [dict get $item commit] \
            source_path $source_path \
            source_sha256 $digest]
        
        set last_blob $blob_oid
    }
    
    return [list $index $inventory $last_blob]
}
