#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "831615b9fbbf774e503dd1c77c82b08368886385c40f7edfefc3f0931453a024", "source_sha256": "923bf738b8c9f14c94d67aa34e68042fd1e5d1a5fac0b6c318ef83a0b6dbeb0d", "target_language": "tcl"}
# github_publisher.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

# Publish queued, provenance-checked artifacts without staging unrelated files.

package require Tcl 8.6
package require http
package require json
package require sha256
package require base64

namespace eval github_publisher {
    variable LANGUAGES [dict create perl5 {} powershell {} perl6 {} tcl {} javascript {} ruby {} python {} lua {} shell {} go {} java {} c {} cpp {} php {} fsharp {} css {}]

    proc flush_observer_outbox {state save} {
        # Replay commit receipts without exposing provider credentials or logs.
        upvar $state s
        set pending [dict getdefault s "observer_commit_outbox" {}]
        if {![dict exists $pending]} {
            error "invalid observer outbox"
        }
        if {[llength $pending] == 0} {
            return true
        }
        set module_path [file join [file dirname [file dirname [file dirname [info script]]]] work abstractions-observer observation_queue.py]
        if {![file exists $module_path]} {
            return false
        }
        # In Tcl we cannot dynamically load Python modules, so we'll simulate enqueueing by calling a Python subprocess
        # This is a limitation of direct translation - in practice you'd want to rewrite the observer logic in Tcl
        try {
            while {[llength $pending] > 0} {
                set commit [lindex $pending 0]
                # Simulate enqueuing by calling Python script
                if {[catch {
                    exec python3 $module_path KikiKari/OpenClaw $commit gateway1-abstractions
                } result]} {
                    return false
                }
                set pending [lrange $pending 1 end]
                dict set s "observer_commit_outbox" $pending
                {*}$save s
            }
            return true
        } on error {} {
            return false
        }
    }

    proc remember_publication {response state save} {
        upvar $state s
        set commit [dict getdefault $response "commit" {}]
        set sha [dict getdefault $commit "sha" ""]
        if {$sha eq "" || ![regexp {^[0-9a-f]{40}$} $sha]} {
            error "missing publication commit"
        }
        set pending [dict getdefault s "observer_commit_outbox" {}]
        if {$sha ni $pending} {
            lappend pending $sha
            dict set s "observer_commit_outbox" $pending
            {*}$save s
        }
        return [flush_observer_outbox s $save]
    }

    proc reconcile_uncertain {state save headers opener} {
        # Recover commit identity after an interrupted Contents API response.
        upvar $state s
        set pending [dict getdefault s "observer_uncertain_publications" {}]
        if {![dict exists $pending]} {
            error "invalid uncertain publications"
        }
        set base "https://api.github.com/repos/KikiKari/OpenClaw/"
        dict for {name digest} $pending {
            try {
                set query [http::formatQuery sha "gateway1-abstractions" path $name per_page 1]
                set url ${base}commits?$query
                set request [$opener $url $headers]
                set commits [json::json2dict [$request]]
                if {[llength $commits] == 0} {
                    # The write may not have reached GitHub. Keep its receipt for
                    # a later attempt; ordinary publication retry remains enabled.
                    continue
                }
                set sha [dict getdefault [lindex $commits 0] "sha" ""]
                if {![regexp {^[0-9a-f]{40}$} $sha]} {
                    continue
                }
                set encoded_name [string map {{ } %20 {/} %2F} $name]
                set url ${base}contents/$encoded_name?ref=$sha
                set request2 [$opener $url $headers]
                set item [json::json2dict [$request2]]
                if {[dict getdefault $item "encoding" ""] ne "base64"} {
                    continue
                }
                set content [dict getdefault $item "content" ""]
                set data [base64::decode $content]
                set computed_digest [sha2::sha256 -hex $data]
                if {$computed_digest ne $digest} {
                    continue
                }
                remember_publication [dict create commit [dict create sha $sha]] s $save
                dict unset s "observer_uncertain_publications" $name
                {*}$save s
            } on error {} {
                continue
            }
        }
    }

    proc mark_uncertain {name digest state save} {
        upvar $state s
        set markers [dict getdefault s "observer_uncertain_publications" {}]
        if {[dict exists $markers $name] && [dict get $markers $name] ne $digest} {
            error "previous publication result remains unknown"
        }
        dict set s "observer_uncertain_publications" $name $digest
        {*}$save s
    }

    proc clear_uncertain {name state save} {
        upvar $state s
        dict unset s "observer_uncertain_publications" $name
        {*}$save s
    }

    proc synchronize_checkout {root {remote "https://github.com/KikiKari/OpenClaw.git"} {branch "gateway1-abstractions"}} {
        # Reconcile a remote snapshot into the checkout without changing its Git history.
        set root [file normalize $root]
        if {![file isdirectory $root]} {
            error "root directory does not exist"
        }
        
        set tmp [file tempfile tempdir "abstractions-snapshot-*"]
        file delete -force $tmp
        set snapshot [file join $tmp repo]
        
        try {
            # Clone repository
            exec git clone --quiet --depth=1 --single-branch \
                --branch $branch -- $remote $snapshot
            
            set revision [exec git -C $snapshot rev-parse HEAD]
            set revision [string trim $revision]
            
            set counts [dict create]
            
            foreach language [lsort [dict keys $LANGUAGES]] {
                set source [file join $snapshot $language]
                set target [file join $root $language]
                
                if {[file islink $source] || [file islink $target]} {
                    error "language directory is a symlink"
                }
                
                if {[file exists $source] && ![file isdirectory $source]} {
                    error "invalid remote language directory"
                }
                
                file mkdir $target
                
                set known_files {}
                foreach p [glob -nocomplain -tails -directory $target *] {
                    set full_path [file join $target $p]
                    if {[file isfile $full_path] && ![file islink $full_path]} {
                        set hash [sha2::sha256 -hex -file $full_path]
                        lappend known_files $hash
                    }
                }
                set known [lsort -unique $known_files]
                
                set files {}
                if {[file exists $source]} {
                    foreach p [glob -nocomplain -tails -directory $source *] {
                        lappend files $p
                    }
                }
                set files [lsort $files]
                
                set invalid_abstraction false
                foreach p $files {
                    set full_path [file join $source $p]
                    if {[file islink $full_path] || ![file isfile $full_path]} {
                        set invalid_abstraction true
                        break
                    }
                }
                if {$invalid_abstraction} {
                    error "invalid remote abstraction"
                }
                
                dict set counts $language [llength $files]
                
                foreach item $files {
                    set item_path [file join $source $item]
                    set data [read_binary_file $item_path]
                    set digest [sha2::sha256 -hex $data]
                    
                    if {$digest in $known} {
                        continue
                    }
                    
                    set destination [file join $target $item]
                    if {[file exists $destination] || [file islink $destination]} {
                        set stem [file rootname $item]
                        set suffix [file extension $item]
                        set destination [file join $target "${stem}__pool_${digest}${suffix}"]
                    }
                    
                    try {
                        write_binary_file $destination $data
                    } on error {} {
                        if {[file islink $destination] || ![file isfile $destination] || 
                            [read_binary_file $destination] ne $data} {
                            error "local abstraction conflict"
                        }
                    }
                    lappend known $digest
                }
            }
            
            return [list $revision $counts]
        } finally {
            file delete -force $tmp
        }
    }

    proc update_status_counts {path revision counts} {
        set text [read_file $path]
        set rows [list "## Bestand" "" "GitHub-Stand: `$revision`" "" "| Zielsprache | Dateien |" "|---|---:|"]
        
        foreach language [lsort [dict keys $LANGUAGES]] {
            lappend rows "| $language | [dict get $counts $language] |"
        }
        
        set total 0
        dict for {lang count} $counts {
            incr total $count
        }
        lappend rows "| **gesamt** | **$total** |" "" ""
        
        # Replace the section using regex
        regsub {(?ms)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)} $text [join $rows \n] updated
        
        if {$updated eq $text} {
            error "status inventory section missing"
        }
        
        write_file $path $updated
    }

    proc queue_artifact {state root path} {
        upvar $state s
        set root [file normalize $root]
        set path [file normalize $path]
        
        if {[file islink $path]} {
            error "artifact must not be a symlink"
        }
        
        set resolved_path [file normalize $path]
        if {![file exists $resolved_path]} {
            error "artifact does not exist"
        }
        
        # Check if path is within root
        set rel_path [fileutil::stripPathPrefix $root $resolved_path]
        set parts [split $rel_path "/"]
        
        if {[lindex $parts 0] ne "STATUS.md"} {
            if {[llength $parts] == 0 || [lindex $parts 0] ni [dict keys $LANGUAGES]} {
                error "artifact is outside a language directory"
            }
        }
        
        set data [read_binary_file $path]
        set digest [sha2::sha256 -hex $data]
        set rel_posix [join $parts "/"]
        
        if {![dict exists [dict getdefault s "ausstehende_veroeffentlichungen" {}]]} {
            dict set s "ausstehende_veroeffentlichungen" {}
        }
        dict set s "ausstehende_veroeffentlichungen" $rel_posix $digest
    }

    proc publish_pending {root state save token {opener http_opener} {sync ""}} {
        upvar $state s
        flush_observer_outbox s $save
        
        set pending [dict getdefault s "ausstehende_veroeffentlichungen" {}]
        if {![dict exists $pending]} {
            error "invalid publication queue"
        }
        
        if {[dict size $pending] == 0 && ($sync eq "") && 
            [dict size [dict getdefault s "observer_uncertain_publications" {}]] == 0} {
            return true
        }
        
        if {$token eq "" || [string trim $token] eq ""} {
            return false
        }
        
        set root [file normalize $root]
        set headers [dict create Authorization "Bearer [string trim $token]" \
                          Accept "application/vnd.github+json" \
                          X-GitHub-Api-Version "2022-11-28" \
                          User-Agent "abstractions-manager"]
                          
        reconcile_uncertain s $save $headers $opener
        
        set success true
        set entries {}
        dict for {name expected} $pending {
            lappend entries [list $name $expected]
        }
        
        # Sort to put STATUS.md last
        set entries [lsort -command {apply {{a b} {
            set name_a [lindex $a 0]
            set name_b [lindex $b 0]
            if {$name_a eq "STATUS.md" && $name_b ne "STATUS.md"} {
                return 1
            } elseif {$name_a ne "STATUS.md" && $name_b eq "STATUS.md"} {
                return -1
            } else {
                return [string compare $name_a $name_b]
            }
        }}} $entries]
        
        set synced false
        foreach entry $entries {
            set name [lindex $entry 0]
            set expected [lindex $entry 1]
            
            try {
                set path [file join $root {*}[split $name "/"]]
                if {[file islink $path]} {
                    error "invalid queued path"
                }
                
                set resolved_path [file normalize $path]
                set rel_path [fileutil::stripPathPrefix $root $resolved_path]
                set computed_rel [join [split $rel_path "/"] "/"]
                if {$computed_rel ne $name} {
                    error "invalid queued path"
                }
                
                set data [read_binary_file $path]
                set computed_digest [sha2::sha256 -hex $data]
                if {$computed_digest ne $expected} {
                    error "queued artifact changed"
                }
                
                if {$name eq "STATUS.md" && $sync ne ""} {
                    if {!$success} {
                        error "artifact publication incomplete"
                    }
                    set sync_result [{*}$sync $root]
                    set revision [lindex $sync_result 0]
                    set counts [lindex $sync_result 1]
                    set synced true
                    
                    update_status_counts $path $revision $counts
                    
                    set data [read_binary_file $path]
                    set expected [sha2::sha256 -hex $data]
                    dict set s "ausstehende_veroeffentlichungen" $name $expected
                    {*}$save s
                }
                
                # Define lookup function
                proc lookup {remote_name} {
                    upvar endpoint endpoint headers headers opener opener
                    set encoded_name [string map {{ } %20 {/} %2F} $remote_name]
                    set endpoint "https://api.github.com/repos/KikiKari/OpenClaw/contents/$encoded_name"
                    set url ${endpoint}?ref=gateway1-abstractions
                    try {
                        set request [$opener $url $headers]
                        set result [json::json2dict [$request]]
                        return [list $endpoint $result]
                    } on error {err opts} {
                        if {[info exists opts(-errorcode)] && 
                            [lindex $opts(-errorcode) 0] eq "HTTP" && 
                            [lindex $opts(-errorcode) 1] == 404} {
                            return [list $endpoint {}]
                        } else {
                            error $err $opts
                        }
                    }
                }
                
                # Define same function
                proc same {existing data} {
                    if {![dict exists $existing]} {
                        return false
                    }
                    if {[dict getdefault $existing "encoding" ""] ne "base64"} {
                        return false
                    }
                    set content [dict getdefault $existing "content" ""]
                    set decoded_data [base64::decode $content]
                    return [string equal $decoded_data $data]
                }
                
                set lookup_result [lookup $name]
                set endpoint [lindex $lookup_result 0]
                set existing [lindex $lookup_result 1]
                
                if {$name eq "STATUS.md" && $existing ne "" && ![same $existing $data]} {
                    set sha [dict getdefault $existing "sha" ""]
                    if {$sha eq "" || ![string is string -strict $sha]} {
                        error "missing remote status version"
                    }
                    set body [encoding convertto utf-8 [json::dict2json [dict create \
                        message "Update abstraction status" \
                        branch "gateway1-abstractions" \
                        content [base64::encode $data] \
                        sha $sha]]]
                    set request [http_request $endpoint PUT $body $headers]
                    mark_uncertain $name $expected s $save
                    set response [$request]
                    set receipt [json::json2dict [$response]]
                    remember_publication $receipt s $save
                    clear_uncertain $name s $save
                } elseif {$existing ne "" && ![same $existing $data]} {
                    # Independent managers can derive different results for one
                    # source. Preserve both without overwriting the remote file.
                    set candidate_parts [split $name "/"]
                    set candidate_name [lindex $candidate_parts end]
                    set candidate_stem [file rootname $candidate_name]
                    set candidate_ext [file extension $candidate_name]
                    set parent_path [lrange $candidate_parts 0 end-1]
                    set alternate_name "${candidate_stem}_[string range $expected 0 11]${candidate_ext}"
                    set alternate [join [concat $parent_path $alternate_name] "/"]
                    set lookup_result2 [lookup $alternate]
                    set existing2 [lindex $lookup_result2 1]
                    if {$existing2 ne "" && ![same $existing2 $data]} {
                        error "remote artifact conflict"
                    }
                }
                
                if {$existing eq ""} {
                    set published_name [regsub {^.*/contents/} $endpoint ""]
                    set published_name [string map {%2F / %20 " "} $published_name]
                    set body [encoding convertto utf-8 [json::dict2json [dict create \
                        message "Publish script abstraction" \
                        branch "gateway1-abstractions" \
                        content [base64::encode $data]]]]
                    set request [http_request $endpoint PUT $body $headers]
                    mark_uncertain $published_name $expected s $save
                    set response2 [$request]
                    set receipt2 [json::json2dict [$response2]]
                    remember_publication $receipt2 s $save
                    clear_uncertain $published_name s $save
                }
                
                dict unset s "ausstehende_veroeffentlichungen" $name
                {*}$save s
            } on error {err opts} {
                set success false
            }
        }
        
        if {$sync ne "" && !$synced} {
            try {
                {*}$sync $root
            } on error {} {
                set success false
            }
        }
        
        return $success
    }
    
    # Helper procedures
    
    proc read_binary_file {filename} {
        set fh [open $filename rb]
        set data [read $fh]
        close $fh
        return $data
    }
    
    proc write_binary_file {filename data} {
        set fh [open $filename wb]
        puts -nonewline $fh $data
        close $fh
    }
    
    proc read_file {filename} {
        set fh [open $filename r]
        set data [read $fh]
        close $fh
        return $data
    }
    
    proc write_file {filename data} {
        set fh [open $filename w]
        puts -nonewline $fh $data
        close $fh
    }
    
    proc http_opener {url headers} {
        set token [dict get $headers Authorization]
        set token [regsub {^Bearer } $token ""]
        array set hdrs {}
        dict for {key value} $headers {
            set hdrs($key) $value
        }
        set http_token [http::geturl $url -headers [array get hdrs] -timeout 60000]
        return $http_token
    }
    
    proc http_request {url method body headers} {
        array set hdrs {}
        dict for {key value} $headers {
            set hdrs($key) $value
        }
        set http_token [http::geturl $url -method $method -headers [array get hdrs] \
                       -query $body -timeout 60000]
        return $http_token
    }
}

# Additional package requirements would need to be handled
# Note: This translation has limitations due to differences between Python and Tcl ecosystems
# Some functionality like dynamic Python imports would need to be reimplemented differently
