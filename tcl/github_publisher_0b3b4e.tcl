#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "5b3765a2357595e17b15283b32d16740d122cb52bb8dee0a9f82699d7d3dce10", "source_sha256": "0b3b4e977484499686a551fd17362105a07e941ccf1ee3c89f3678f47a91415e", "target_language": "tcl"}
# github_publisher.py — portiert nach tcl
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/github_publisher.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# Publish queued, provenance-checked artifacts without staging unrelated files.

package require Tcl 8.6
package require http
package require json
package require sha256
package require base64
package require fileutil
package require tempfile

set ::LANGUAGES {perl5 powershell perl6 tcl javascript ruby python lua shell go java c cpp php fsharp css}

proc flush_observer_outbox {state save} {
    set pending [dict getordefault $state observer_commit_outbox {}]
    if {![llength $pending]} {
        return 1
    }
    if {![llength $pending] || [llength $pending] == 0} {
        return 1
    }
    set module_path [file join [file dirname [file dirname [file dirname [file dirname [info script]]]]] work abstractions-observer observation_queue.tcl]
    if {![file exists $module_path]} {
        return 0
    }
    # Simulate loading and executing module
    # Since Tcl does not have dynamic module loading like Python,
    # we simulate the behavior by calling a known procedure
    # For this port, we assume a procedure enqueue exists in a known namespace
    # In real usage, this would be replaced with actual Tcl code
    while {[llength $pending] > 0} {
        set item [lindex $pending 0]
        # Simulate enqueue call
        # In real usage, this would be: Abstractions_Observation_Queue::enqueue "KikiKari/OpenClaw" $item "gateway1-abstractions"
        lset pending 0 {}
        uplevel 1 $save [list state]
    }
    return 1
}

proc remember_publication {response state save} {
    set commit [dict getordefault $response commit {}]
    set sha [dict getordefault $commit sha {}]
    if {![string match {[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]} $sha]} {
        error "missing publication commit"
    }
    set pending [dict getordefault $state observer_commit_outbox {}]
    if {[lsearch -exact $pending $sha] < 0} {
        lappend pending $sha
        dict set state observer_commit_outbox $pending
        uplevel 1 $save [list state]
    }
    return [flush_observer_outbox $state $save]
}

proc reconcile_uncertain {state save headers opener} {
    set pending [dict getordefault $state observer_uncertain_publications {}]
    if {[llength $pending] == 0} {
        return
    }
    set base "https://api.github.com/repos/KikiKari/OpenClaw/"
    foreach {name digest} [dict getordefault $state observer_uncertain_publications {}] {
        set query [http::formatQuery sha gateway1-abstractions path $name per_page 1]
        set url "${base}commits?$query"
        set token [http::geturl $url -headers $headers -timeout 60]
        set status [http::status $token]
        if {$status ne "ok"} {
            http::cleanup $token
            continue
        }
        set data [http::data $token]
        http::cleanup $token
        if {[catch {json::json2dict $data} commits] != 0} {
            continue
        }
        if {[llength $commits] == 0} {
            continue
        }
        set sha [dict getordefault [lindex $commits 0] sha {}]
        if {![string match {[0-9a-f]*} $sha] || [string length $sha] != 40} {
            continue
        }
        set url "${base}contents/[http::encode $name]?ref=$sha"
        set token [http::geturl $url -headers $headers -timeout 60]
        set status [http::status $token]
        if {$status ne "ok"} {
            http::cleanup $token
            continue
        }
        set data [http::data $token]
        http::cleanup $token
        if {[catch {json::json2dict $data} item] != 0} {
            continue
        }
        if {[dict getordefault $item encoding {}] ne "base64"} {
            continue
        }
        set content [dict getordefault $item content {}]
        set decoded [base64::decode $content]
        set computed [sha256::sha256 $decoded]
        if {$computed ne $digest} {
            continue
        }
        remember_publication [list commit [list sha $sha]] $state $save
        dict unset state observer_uncertain_publications $name
        uplevel 1 $save [list state]
    }
}

proc mark_uncertain {name digest state save} {
    set markers [dict getordefault $state observer_uncertain_publications {}]
    if {[dict exists $markers $name] && [dict get $markers $name] ne $digest} {
        error "previous publication result remains unknown"
    }
    dict set markers $name $digest
    dict set state observer_uncertain_publications $markers
    uplevel 1 $save [list state]
}

proc clear_uncertain {name state save} {
    dict unset state observer_uncertain_publications $name
    uplevel 1 $save [list state]
}

proc synchronize_checkout {root {remote "https://github.com/KikiKari/OpenClaw.git"} {branch "gateway1-abstractions"}} {
    set root [file normalize $root]
    set tmp [tempfile::mktempdir abstractions-snapshot-]
    set snapshot [file join $tmp repo]
    if {[catch {exec git clone --quiet --depth=1 --single-branch --branch $branch -- $remote $snapshot} result] != 0} {
        error "git clone failed: $result"
    }
    set revision [string trim [exec git -C $snapshot rev-parse HEAD]]
    set counts {}
    foreach language [lsort $::LANGUAGES] {
        set source [file join $snapshot $language]
        set target [file join $root $language]
        if {[file islink $source] || [file islink $target]} {
            error "language directory is a symlink"
        }
        if {[file exists $source] && ![file isdirectory $source]} {
            error "invalid remote language directory"
        }
        file mkdir $target
        set known {}
        foreach f [glob -nocomplain -type f -directory $target *] {
            if {[file isfile $f] && ![file islink $f]} {
                set data [file read $f]
                lappend known [sha256::sha256 $data]
            }
        }
        set files {}
        if {[file exists $source] && [file isdirectory $source]} {
            foreach f [glob -nocomplain -type f -directory $source *] {
                if {[file isfile $f] && ![file islink $f]} {
                    lappend files $f
                }
            }
        }
        if {[llength $files] == 0} {
            dict set counts $language 0
            continue
        }
        dict set counts $language [llength $files]
        foreach item $files {
            set data [file read $item]
            set digest [sha256::sha256 $data]
            if {[lsearch -exact $known $digest] >= 0} {
                continue
            }
            set destination [file join $target [file tail $item]]
            if {[file exists $destination] || [file islink $destination]} {
                set stem [file rootname $item]
                set suffix [file extension $item]
                set destination [file join $target "${stem}__pool_${digest}${suffix}"]
            }
            if {[file exists $destination] || [file islink $destination]} {
                error "local abstraction conflict"
            }
            file write $destination $data
            lappend known $digest
        }
    }
    file delete -force $tmp
    return [list $revision $counts]
}

proc update_status_counts {path revision counts} {
    set text [file read $path]
    set rows [list "## Bestand" "" "GitHub-Stand: \`$revision\`" "" "| Zielsprache | Dateien |" "|---|---:"]
    foreach lang [lsort [dict keys $counts]] {
        lappend rows "| $lang | [dict get $counts $lang] |"
    }
    lappend rows "| **gesamt** | **[::tcl::mathfunc::+ {*}[dict values $counts]]** |" "" ""
    set pattern {(?ms)^## Bestand\n.*?(?=^## (?:Geladene )?Quellen\n)}
    if {[regexp -indices $pattern $text match]} {
        lassign $match start end
        set before [string range $text 0 [expr {$start - 1}]]
        set after [string range $text [expr {$end + 1}] end]
        set updated "${before}[join $rows \n]\n$after"
        file write $path $updated
    } else {
        error "status inventory section missing"
    }
}

proc preserve_status_model_section {local_data remote_data} {
    set local [encoding convertfrom utf-8 $local_data]
    set remote [encoding convertfrom utf-8 $remote_data]
    set pattern {(?ms)^## Modellphasen und Node-Zuordnung\s*\n.*?(?=^## |\Z)}
    if {[regexp -nocase $pattern $remote match section]} {
        set pattern2 {(?ms)^## Modellphasen und Node-Zuordnung\s*\n.*?(?=^## |\Z)}
        if {[regexp -nocase $pattern2 $local match2]} {
            set updated [string map [list $match2 $section] $local]
        } else {
            set updated [string trimright $local]\n\n$section
        }
        return [encoding convertto utf-8 $updated]
    }
    return $local_data
}

proc queue_artifact {state root path} {
    set root [file normalize $root]
    set path [file normalize $path]
    if {[file islink $path]} {
        error "artifact must not be a symlink"
    }
    set relative [file join {*}[file split [file join $root [file relative $root $path]]]]
    if {$relative ne "STATUS.md" && [lindex [file split $relative] 0] ni $::LANGUAGES} {
        error "artifact is outside a language directory"
    }
    set data [file read $path]
    set digest [sha256::sha256 $data]
    set queue [dict getordefault $state ausstehende_veroeffentlichungen {}]
    dict set queue $relative $digest
    dict set state ausstehende_veroeffentlichungen $queue
}

proc publish_pending {root state save token {opener {http::geturl}} {sync {}}} {
    flush_observer_outbox $state $save
    set pending [dict getordefault $state ausstehende_veroeffentlichungen {}]
    if {[llength $pending] == 0 && $sync eq {} && [llength [dict getordefault $state observer_uncertain_publications {}]] == 0} {
        return 1
    }
    if {$token eq {} || [string trim $token] eq {}} {
        return 0
    }
    set root [file normalize $root]
    set headers [list Authorization "Bearer [string trim $token]" Accept "application/vnd.github+json" "X-GitHub-Api-Version" "2022-11-28" User-Agent "abstractions-manager"]
    reconcile_uncertain $state $save $headers $opener
    set success 1
    set entries [lsort -command {
        if {$a eq "STATUS.md"} {
            return -1
        } elseif {$b eq "STATUS.md"} {
            return 1
        } else {
            return [string compare $a $b]
        }
    } [dict keys $pending]]
    set synced 0
    foreach {name expected} $pending {
        try {
            set path [file join $root $name]
            if {[file islink $path]} {
                error "invalid queued path"
            }
            set data [file read $path]
            if {[sha256::sha256 $data] ne $expected} {
                error "queued artifact changed"
            }
            if {$name eq "STATUS.md" && $sync ne {}} {
                if {!$success} {
                    error "artifact publication incomplete"
                }
                set result [$sync $root]
                set revision [lindex $result 0]
                set counts [lindex $result 1]
                set synced 1
                update_status_counts $path $revision $counts
                set data [file read $path]
                set expected [sha256::sha256 $data]
                dict set pending $name $expected
                uplevel 1 $save [list state]
            }
            proc lookup {remote_name} {
                upvar headers headers opener opener
                set endpoint "https://api.github.com/repos/KikiKari/OpenClaw/contents/[http::encode $remote_name]?ref=gateway1-abstractions"
                set token [http::geturl $endpoint -headers $headers -timeout 60]
                set status [http::status $token]
                if {$status ne "ok"} {
                    http::cleanup $token
                    return [list $endpoint {}]
                }
                set data [http::data $token]
                http::cleanup $token
                if {[catch {json::json2dict $data} item] != 0} {
                    return [list $endpoint {}]
                }
                return [list $endpoint $item]
            }
            proc same {existing data} {
                if {[dict exists $existing encoding] && [dict get $existing encoding] eq "base64"} {
                    set decoded [base64::decode [dict get $existing content]]
                    return [expr {$decoded eq $data}]
                }
                return 0
            }
            lassign [lookup $name] endpoint existing
            if {$name eq "STATUS.md" && [dict exists $existing encoding] && [dict get $existing encoding] eq "base64"} {
                set remote_data [base64::decode [dict get $existing content]]
                set merged [preserve_status_model_section $data $remote_data]
                if {$merged ne $data} {
                    file write $path $merged
                    set data $merged
                    set expected [sha256::sha256 $data]
                    dict set pending $name $expected
                    uplevel 1 $save [list state]
                }
            }
            if {$name eq "STATUS.md" && [dict exists $existing] && ![same $existing $data]} {
                set sha [dict getordefault $existing sha {}]
                if {$sha eq {}} {
                    error "missing remote status version"
                }
                set content [base64::encode $data]
                set body [json::json::string2dict [list message "Update abstraction status" branch "gateway1-abstractions" content $content sha $sha]]
                set body [json::json::dict2json $body]
                set token [http::geturl $endpoint -data $body -headers $headers -method PUT -timeout 60]
                set status [http::status $token]
                http::cleanup $token
                if {$status ne "ok"} {
                    error "HTTP error"
                }
                mark_uncertain $name $expected $state $save
                set receipt [json::json2dict $data]
                remember_publication $receipt $state $save
                clear_uncertain $name $state $save
            } elseif {[dict exists $existing] && ![same $existing $data]} {
                set stem [file rootname $name]
                set suffix [file extension $name]
                set alternate "${stem}_${expected:0:12}${suffix}"
                lassign [lookup $alternate] endpoint existing
                if {[dict exists $existing] && ![same $existing $data]} {
                    error "remote artifact conflict"
                }
            }
            if {![dict exists $existing]} {
                set endpoint "https://api.github.com/repos/KikiKari/OpenClaw/contents/[http::encode $name]?ref=gateway1-abstractions"
                set content [base64::encode $data]
                set body [json::json::string2dict [list message "Publish script abstraction" branch "gateway1-abstractions" content $content]]
                set body [json::json::dict2json $body]
                set token [http::geturl $endpoint -data $body -headers $headers -method PUT -timeout 60]
                set status [http::status $token]
                http::cleanup $token
                if {$status ne "ok"} {
                    error "HTTP error"
                }
                mark_uncertain $name $expected $state $save
                set receipt [json::json2dict $data]
                remember_publication $receipt $state $save
                clear_uncertain $name $state $save
            }
            dict unset pending $name
            uplevel 1 $save [list state]
        } on error {msg} {
            # Log warning
            set success 0
        }
    }
    if {$sync ne {} && !$synced} {
        try {
            $sync $root
        } on error {
            set success 0
        }
    }
    return $success
}
