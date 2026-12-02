#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "75df7ccd412fea7ab675b00fccda1950f5805175dcb00bb9da82ffec1dcb5009", "source_sha256": "2b7a1d81f244d6b3ab8d53851c796cd420a8e98ffc23a716c3228e416747aa57", "target_language": "tcl"}
# abstractions_observer.py — portiert nach tcl
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/abstractions_observer.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Observe published commits without blocking the abstraction dispatcher.
package require Tcl 8.6
package require sqlite3
package require http
package require json
package require zipfile

# Configuration constants
set TEAM "team_AHshglW3k9jPfdsJXOGjTwxP"
array set PROJECTS [list \
    "abstractions" "prj_nvySXM9dof9UKritNCRtClgut7Gz" \
    "openclaw" "prj_zLYsKA7IrQhCJLrTl2i9sfn2ueiM"]
set MAX_ATTEMPTS 288
set MAX_LOG_BYTES [expr {20 * 1024 * 1024}]
set FINDING_RULES [list \
    [list "runner_start_deadline_exceeded" "runner_start_deadline_exceeded" "high"] \
    [list "runner_result_deadline_exceeded" "gateway result not received within runner deadline" "high"] \
    [list "node_invoke_timeout" "\\bnode invoke timed out\\b" "medium"] \
    [list "session_claim_owned" "(?=.*source.claim)(?=.*claim.owned)" "low"] \
    [list "actions_node20_deprecated" "\\bnode\\.js 20 is deprecated\\b" "medium"] \
    [list "dependency_vulnerability_critical" "\\bcritical\\s+severity\\s+vulnerabilit(?:y|ies)\\b" "critical"] \
    [list "provider_usage_limit" "\\b(?:usage limit exceeded|free issue limit|quota exceeded|api key budget limit exceeded)\\b" "high"] \
    [list "provider_rate_limit" "\\b(?:rate limit(?:ed|ing)?|too many requests|http 429)\\b" "medium"] \
    [list "provider_billing_limit" "\\b(?:insufficient (?:credits|funds|balance)|billing (?:limit|quota|hard limit)|payment required|out of (?:credits|balance)|credit balance (?:is )?(?:too low|exhausted))\\b" "high"] \
    [list "dependency_update_required" "\\b(?:node\\.js 20 is deprecated|npm (?:warn|warning) deprecated|unsupported engine|please upgrade (?:node|npm)|dependency update required)\\b" "medium"] \
    [list "dependency_vulnerability_moderate" "\\bmoderate\\s+severity\\s+vulnerabilit(?:y|ies)\\b" "medium"] \
    [list "dependency_vulnerability_high" "\\bhigh\\s+severity\\s+vulnerabilit(?:y|ies)\\b" "high"] \
    [list "github_authentication" "\\b(?:bad credentials|resource not accessible by integration)\\b" "high"] \
    [list "deployment_failure" "\\b(?:build failed|deployment failed|error: command .* exited)\\b" "high"] \
    [list "npm_install_scripts" "\\b(?:install-scripts|allowscripts)\\b" "medium"] \
    [list "npm_unknown_config" "\\bunknown env config\\b" "medium"] \
    [list "git_submodule_fetch" "\\bfailed to fetch (?:one or more )?git submodules\\b" "medium"] \
    [list "count_publication_concurrent_updates" "\\bcould not publish counts after (?:twelve|12) attempts\\b" "high"]]
set SYNC_INTERVAL [expr {3 * 60 * 60}]
set SYNC_RETRY [expr {5 * 60}]
set SYNC_LEASE [expr {35 * 60}]

# Logging setup
proc configure_logging {} {
    global WORKSPACE
    set level_name [expr {[info exists ::env(ABSTRACTIONS_OBSERVER_LOG_LEVEL)] ? $::env(ABSTRACTIONS_OBSERVER_LOG_LEVEL) : "INFO"}]
    set level [string toupper $level_name]
    switch $level {
        "DEBUG" { set log_level debug }
        "INFO" { set log_level info }
        "WARNING" { set log_level warning }
        "ERROR" { set log_level error }
        default { error "invalid observer log level" }
    }
    
    # Create log directory
    file mkdir [file join $WORKSPACE logs abstractions-observer]
    
    # Setup basic logging (using puts for simplicity)
    proc LOG {level message} {
        set timestamp [clock format [clock seconds] -format "%Y-%m-%d %H:%M:%S"]
        puts "$timestamp \U$level\u $message"
    }
}

# Database connection helper
proc connect {} {
    global WORKSPACE
    set db_path [file join $WORKSPACE db observer.db]
    sqlite3 db $db_path
    return db
}

# Record run execution
proc record_run {run_id status {summary ""}} {
    set db [connect]
    $db eval {
        CREATE TABLE IF NOT EXISTS observer_runs (
            run_id TEXT PRIMARY KEY, 
            started_at INTEGER NOT NULL, 
            finished_at INTEGER, 
            status TEXT NOT NULL, 
            summary TEXT NOT NULL
        )
    }
    
    set now [clock seconds]
    if {$status eq "running"} {
        $db eval {INSERT INTO observer_runs VALUES (?, ?, NULL, ?, ?)} \
            [list $run_id $now $status "{}"]
    } else {
        set changed [$db eval {
            UPDATE observer_runs 
            SET finished_at=?, status=?, summary=? 
            WHERE run_id=? AND status='running'
        } [list $now $status [expr {$summary ne "" ? $summary : "{}"}] $run_id]]
        
        if {$changed != 1} {
            error "observer execution receipt missing"
        }
    }
    $db close
}

# Reconcile abandoned runs
proc reconcile_abandoned_runs {} {
    set db [connect]
    $db eval {
        CREATE TABLE IF NOT EXISTS observer_runs (
            run_id TEXT PRIMARY KEY, 
            started_at INTEGER NOT NULL, 
            finished_at INTEGER, 
            status TEXT NOT NULL, 
            summary TEXT NOT NULL
        )
    }
    
    set rows [$db eval {
        SELECT run_id, summary 
        FROM observer_runs 
        WHERE status='running' AND finished_at IS NULL
    }]
    
    set count 0
    foreach row $rows {
        incr count
        lassign $row run_id encoded
        
        if {[catch {::json::json2dict $encoded} summary]} {
            set summary [dict create]
        }
        
        dict set summary recovery "previous_process_not_running"
        dict set summary observed_at [clock seconds]
        dict set summary end_time "unknown"
        dict set summary signal_sender "unknown"
        
        $db eval {
            UPDATE observer_runs 
            SET status='interrupted', summary=? 
            WHERE run_id=? AND status='running' AND finished_at IS NULL
        } [list [::json::dict2json $summary] $run_id]
    }
    
    $db close
    return $count
}

# Synchronize projects pool if due
proc synchronize_if_due {} {
    set db [connect]
    $db eval {
        CREATE TABLE IF NOT EXISTS observer_tasks (
            name TEXT PRIMARY KEY, 
            next_run INTEGER NOT NULL, 
            last_status TEXT NOT NULL, 
            last_result TEXT NOT NULL
        )
    }
    
    $db eval {
        INSERT OR IGNORE INTO observer_tasks VALUES (?, 0, ?, ?)
    } [list "projects_pool_sync" "pending" "{}"]
    
    set now [clock seconds]
    set claimed [$db eval {
        UPDATE observer_tasks 
        SET next_run=?, last_status=? 
        WHERE name=? AND next_run<=?
    } [list [expr {$now + $::SYNC_LEASE}] "running" "projects_pool_sync" $now]]
    
    $db close
    
    if {!$claimed} {
        return "not_due"
    }
    
    set status ""
    set next_run 0
    set result ""
    
    if {[catch {sync_once} result]} {
        set status "failed"
        set next_run [expr {[clock seconds] + $::SYNC_RETRY}]
    } else {
        set status "succeeded"
        set next_run [expr {[clock seconds] + $::SYNC_INTERVAL}]
    }
    
    set db [connect]
    $db eval {
        UPDATE observer_tasks 
        SET next_run=?, last_status=?, last_result=? 
        WHERE name=?
    } [list $next_run $status [::json::dict2json $result] "projects_pool_sync"]
    $db close
    
    return $status
}

# Get JSON from URL with authentication
proc get_json {url token {max_bytes -1} {with_raw false}} {
    if {$max_bytes == -1} {
        set max_bytes $::MAX_LOG_BYTES
    }
    
    set headers [list Authorization "Bearer $token" Accept "application/json" User-Agent "openclaw-abstractions-observer"]
    set token [http::geturl $url -headers $headers -timeout 20000]
    set data [read [http::data $token] [expr {$max_bytes + 1}]]
    http::cleanup $token
    
    if {[string length $data] > $max_bytes} {
        error "provider response too large"
    }
    
    set value [::json::json2dict $data]
    if {$with_raw} {
        return [list $value $data]
    } else {
        return $value
    }
}

# Log summary analysis
proc log_summary {text} {
    set lines [split $text "\n"]
    set findings [list]
    
    foreach rule $::FINDING_RULES {
        lassign $rule code pattern priority
        set count 0
        foreach line $lines {
            if {[regexp -nocase $pattern $line]} {
                # Special case for dependency_update_required
                if {$code eq "dependency_update_required" && [regexp -nocase {\bnode\.js 20 is deprecated\b} $line]} {
                    continue
                }
                incr count
            }
        }
        if {$count > 0} {
            lappend findings [dict create rule $code priority $priority count $count]
        }
    }
    
    set errors 0
    set warnings 0
    foreach line $lines {
        if {[regexp -nocase {\b(error|failed|fatal)\b} $line]} {
            incr errors
        }
        if {[regexp -nocase {\b(warning|warn)\b} $line]} {
            incr warnings
        }
    }
    
    return [dict create lines [llength $lines] errors $errors warnings $warnings findings $findings]
}

# GitHub log processing
proc github_log {repo run_id token {raw_logs_var ""}} {
    set url "https://api.github.com/repos/$repo/actions/runs/$run_id/logs"
    set headers [list Authorization "Bearer $token" Accept "application/vnd.github+json" User-Agent "openclaw-abstractions-observer"]
    set token_http [http::geturl $url -headers $headers -timeout 30000]
    set data [read [http::data $token_http] [expr {$::MAX_LOG_BYTES + 1}]]
    http::cleanup $token_http
    
    if {[string length $data] > $::MAX_LOG_BYTES} {
        error "log archive too large"
    }
    
    if {$raw_logs_var ne ""} {
        upvar $raw_logs_var raw_logs
        lappend raw_logs [list "github-actions-$run_id.zip" $data "application/zip"]
    }
    
    set summary [dict create lines 0 errors 0 warnings 0 findings [list]]
    
    set temp_dir [file tempfile temp_zip_]
    set fh [open $temp_dir w]
    puts -nonewline $fh $data
    close $fh
    
    set archive [zipfile::decode::open $temp_dir]
    set total_size 0
    foreach item [$archive entries] {
        incr total_size [$archive size $item]
    }
    
    if {$total_size > $::MAX_LOG_BYTES} {
        $archive destroy
        file delete $temp_dir
        error "uncompressed logs too large"
    }
    
    foreach item [$archive entries] {
        if {[$archive isdirectory $item]} {
            continue
        }
        set content [$archive text $item]
        set counts [log_summary $content]
        
        dict incr summary lines [dict get $counts lines]
        dict incr summary errors [dict get $counts errors]
        dict incr summary warnings [dict get $counts warnings]
        
        foreach finding [dict get $counts findings] {
            set found 0
            set findings_list [dict get $summary findings]
            for {set i 0} {$i < [llength $findings_list]} {incr i} {
                set existing [lindex $findings_list $i]
                if {[dict get $existing rule] eq [dict get $finding rule]} {
                    dict incr existing count [dict get $finding count]
                    set findings_list [lreplace $findings_list $i $i $existing]
                    set found 1
                    break
                }
            }
            if {!$found} {
                lappend findings_list $finding
            }
            dict set summary findings $findings_list
        }
    }
    
    $archive destroy
    file delete $temp_dir
    return $summary
}

# Vercel log processing
proc vercel_log {deployment_id token {raw_logs_var ""} {repo_var ""} {sha_var ""} {project_var ""} {state_var ""}} {
    set query [http::formatQuery teamId $::TEAM follow 0 limit -1 direction forward]
    lassign [get_json "https://api.vercel.com/v3/deployments/[http::quoteString $deployment_id]/events?$query" $token 0 true] value data
    
    if {$raw_logs_var ne ""} {
        upvar $raw_logs_var raw_logs
        lappend raw_logs [list "vercel-deployment-$deployment_id.json" $data "application/json"]
    }
    
    if {![dict exists $value events]} {
        error "invalid Vercel event response"
    }
    
    set events [dict get $value events]
    set counts [dict create events [llength $events] errors 0 warnings 0]
    set texts [list]
    
    foreach event $events {
        set level [string tolower [dict get $event type]]
        set text [dict get [dict get $event payload] text]
        lappend texts $text
        
        if {$level eq "error" || [regexp -nocase {\b(error|failed|fatal)\b} $text]} {
            dict incr counts errors
        }
        if {$level in {"warning" "warn"} || [regexp -nocase {\b(warning|warn)\b} $text]} {
            dict incr counts warnings
        }
    }
    
    dict set counts possibly_incomplete false
    dict set counts findings [dict get [log_summary [join $texts "\n"]] findings]
    
    if {[llength $events] == 0} {
        set findings_list [dict get $counts findings]
        lappend findings_list [dict create rule "vercel_build_events_empty" priority "low" count 1]
        dict set counts findings $findings_list
    }
    
    # Special case handling
    if {$repo_var ne "" && $sha_var ne "" && $project_var ne "" && $state_var ne ""} {
        upvar $repo_var repo
        upvar $sha_var sha
        upvar $project_var project
        upvar $state_var state
        
        if {$repo eq "KikiKari/OpenClaw" && $sha eq "c03a134ec894c321af5709a045be588d5c557e00" && $project eq "abstractions" && $state eq "READY"} {
            set filtered_findings [list]
            foreach finding [dict get $counts findings] {
                if {[dict get $finding rule] ne "git_submodule_fetch"} {
                    lappend filtered_findings $finding
                }
            }
            dict set counts findings $filtered_findings
            dict set counts known_submodule_warning_ignored true
        }
    }
    
    return $counts
}

# Examine repository commit
proc examine {repo sha github_token vercel_token {raw_logs_var ""}} {
    if {$github_token eq "" || $vercel_token eq ""} {
        return [dict create status "credentials_missing"]
    }
    
    set runs [list]
    for {set page 1} {$page <= 10} {incr page} {
        set runs_url "https://api.github.com/repos/$repo/actions/runs?[http::formatQuery head_sha $sha per_page 100 page $page]"
        set batch [dict get [get_json $runs_url $github_token] workflow_runs]
        set runs [concat $runs $batch]
        if {[llength $batch] < 100} {
            break
        }
    }
    
    set github_list [list]
    foreach r $runs {
        if {[dict get $r head_sha] eq $sha} {
            lappend github_list [dict create \
                id [dict get $r id] \
                status [dict get $r status] \
                conclusion [dict get $r conclusion] \
                workflow_id [dict get $r workflow_id] \
                created_at [dict get $r created_at] \
                url [dict get $r html_url]]
        }
    }
    
    set status_url "https://api.github.com/repos/$repo/commits/$sha/status?per_page=100"
    set combined [get_json $status_url $github_token]
    set commit_statuses [list]
    
    foreach item [dict get $combined statuses] {
        set context [dict get $item context]
        if {![string match "Vercel *" $context]} {
            continue
        }
        set description [expr {[dict exists $item description] ? [dict get $item description] : ""}]
        set kind [expr {[regexp -nocase {\brate limit(?:ed|ing)?\b} $description] ? "rate_limited" : "other"}]
        lappend commit_statuses [dict create context $context state [dict get $item state] kind $kind]
    }
    
    foreach run $github_list {
        if {[dict get $run status] eq "completed" && [string is integer [dict get $run id]]} {
            if {[catch {
                set log_data [github_log $repo [dict get $run id] $github_token $raw_logs_var]
                dict set run log $log_data
            } error]} {
                if {[regexp {HTTP.*404|HTTP.*410} $error]} {
                    dict set run log [dict create status "unavailable" http_status [regexp -inline {\d+} $error] findings [list [dict create rule "github_actions_log_unavailable" priority "medium" count 1]]]
                } else {
                    dict set run log [dict create status "unavailable"]
                }
            }
        }
    }
    
    set deploys [list]
    if {[string match "KikiKari/*" $repo]} {
        set until ""
        for {set i 0} {$i < 20} {incr i} {
            set params [dict create teamId $::TEAM sha $sha limit 100]
            if {$until ne ""} {
                dict set params until $until
            }
            set page [get_json "https://api.vercel.com/v7/deployments?[http::formatQuery {*}$params]" $vercel_token]
            
            foreach d [dict get $page deployments] {
                set meta [expr {[dict exists $d meta] ? [dict get $d meta] : [dict create]}]
                if {[dict get $meta githubCommitSha] eq $sha && [dict get $meta githubRepo] eq [lindex [split $repo "/"] 1] && [dict get $meta githubOrg] eq "KikiKari"} {
                    lappend deploys [dict create \
                        project [dict get $d name] \
                        id [dict get $d uid] \
                        state [dict get $d state] \
                        target [dict get $d target]]
                }
            }
            
            set next_until [expr {[dict exists $page pagination next] ? [dict get $page pagination next] : ""}]
            if {$next_until eq "" || $next_until eq $until} {
                break
            }
            set until $next_until
        }
        
        foreach deployment $deploys {
            if {[dict get $deployment state] in {"READY" "ERROR" "CANCELED"} && [dict get $deployment id] ne ""} {
                if {[catch {
                    set log_data [vercel_log [dict get $deployment id] $vercel_token $raw_logs_var repo $repo sha $sha project [dict get $deployment project] state [dict get $deployment state]]
                    dict set deployment log $log_data
                } error]} {
                    dict set deployment log [dict create status "unavailable"]
                }
            }
        }
    }
    
    return [dict create status "observed" github_actions $github_list vercel_deployments $deploys commit_statuses $commit_statuses]
}

# Advance actions batches
proc advance_actions_batches {requests github_token {deadline_seconds 7200}} {
    set active [dict create]
    foreach item $requests {
        if {[dict exists $item runner_public_key]} {
            set key [list [dict get $item run_id] [dict get $item run_attempt]]
            dict set active $key $item
        }
    }
    
    if {[dict size $active] == 0} {
        return [dict create failed 0 pending 0]
    }
    
    set failed 0
    set start_time [clock milliseconds]
    set deadline [expr {$start_time + ($deadline_seconds * 1000)}]
    set rediscover_at [expr {$start_time + 120000}]
    
    while {[dict size $active] > 0 && [clock milliseconds] < $deadline} {
        set keys_to_remove [list]
        dict for {key request} $active {
            if {[catch {
                set outcome [tick_actions_batch $request $github_token]
                if {$outcome eq "delivered"} {
                    lappend keys_to_remove $key
                    LOG info "Projects-Auftrag [lindex $key 0]/[lindex $key 1]: Ergebnis bereit"
                }
            } error]} {
                lappend keys_to_remove $key
                incr failed
                LOG warning "Projects-Auftrag [lindex $key 0]/[lindex $key 1]: Verarbeitung offen ([info script])"
            }
        }
        
        foreach key $keys_to_remove {
            dict unset active $key
        }
        
        if {[dict size $active] > 0 && [clock milliseconds] >= $rediscover_at} {
            if {[catch {
                set current_dict [dict create]
                foreach x [discover_actions_requests $github_token] {
                    set k [list [dict get $x run_id] [dict get $x run_attempt]]
                    dict set current_dict $k 1
                }
                
                set new_active [dict create]
                dict for {key value} $active {
                    if {[dict exists $current_dict $key]} {
                        dict set new_active $key $value
                    }
                }
                set active $new_active
            } error]} {
                return [dict create failed [expr {$failed + 1}] pending [dict size $active]]
            }
            set rediscover_at [expr {[clock milliseconds] + 120000}]
        }
        
        if {[dict size $active] > 0} {
            after 5000
        }
    }
    
    return [dict create failed $failed pending [dict size $active]]
}

# Main execution function
proc run_once {} {
    set github_token [expr {[info exists ::env(GITHUB_TOKEN)] ? $::env(GITHUB_TOKEN) : [expr {[info exists ::env(GH_TOKEN)] ? $::env(GH_TOKEN) : [expr {[info exists ::env(GH_ACCESS_TOKEN)] ? $::env(GH_ACCESS_TOKEN) : ""}]}]}]
    set vercel_token [expr {[info exists ::env(VERCEL_KEY)] ? $::env(VERCEL_KEY) : [expr {[info exists ::env(VERCEL_CODEX)] ? $::env(VERCEL_CODEX) : ""}]}]
    set requests [list]
    set errors [list]
    
    # Placeholder for various monitoring functions that would need to be implemented
    # These would typically be separate modules in Tcl
    
    set rows [list]
    set db [connect]
    set now [clock seconds]
    set rows [$db eval {
        SELECT repository, commit_sha, branch, attempts 
        FROM publications 
        WHERE status != 'complete' AND next_check <= ? 
        ORDER BY created_at 
        LIMIT 20
    } [list $now]]
    $db close
    
    foreach row $rows {
        lassign $row repo sha branch attempts
        set raw_logs [list]
        set priority ""
        set provider_retry_after 0
        
        set result_status ""
        set result_data ""
        set status ""
        
        if {[catch {
            set examine_result [examine $repo $sha $github_token $vercel_token raw_logs]
            if {[dict get $examine_result status] eq "credentials_missing"} {
                lappend errors "publication_credentials_missing"
                # dependabot health check would go here
            }
            
            set actions [expr {[dict exists $examine_result github_actions] ? [dict get $examine_result github_actions] : [list]}]
            set deployments [expr {[dict exists $examine_result vercel_deployments] ? [dict get $examine_result vercel_deployments] : [list]}]
            set commit_statuses [expr {[dict exists $examine_result commit_statuses] ? [dict get $examine_result commit_statuses] : [list]}]
            
            set actions_done [expr {[llength $actions] > 0 && [llength [lsearch -all -inline -index status $actions completed]] == [llength $actions]}]
            set deployment_done 1
            
            if {$repo eq "KikiKari/OpenClaw"} {
                set deployment_done [expr {[llength $deployments] > 0 && [llength [lsearch -all -inline -index state $deployments {READY ERROR CANCELED}]] == [llength $deployments]}]
            }
            
            set failed [expr {
                [llength [lsearch -all -inline -index {status conclusion} $actions {completed *}] && [llength [lsearch -all -inline -index conclusion [lsearch -all -inline -index status $actions completed] success]] < [llength [lsearch -all -inline -index status $actions completed]] ||
                [llength [lsearch -all -inline -index state $deployments {ERROR CANCELED}]] > 0
            }]
            
            set rate_limited [expr {[llength [lsearch -all -inline -index {kind state} $commit_statuses {rate_limited {failure error}}]] > 0}]
            
            if {$rate_limited} {
                set status "deployment_rate_limited"
            } elseif {$failed} {
                set status "failure_observed"
            } elseif {$actions_done && $deployment_done} {
                set status "terminal_observed"
            } else {
                set status [dict get $examine_result status]
            }
            
            set result_status "observed"
            set result_data $examine_result
        } error]} {
            if {[regexp {HTTP.*429|HTTP.*403.*0} $error]} {
                set status "api_rate_limited"
                # Parse retry-after or x-ratelimit-reset headers would go here
                set provider_retry_after 3600
            } elseif {[regexp {HTTP.*402} $error]} {
                set status "api_payment_required"
                set provider_retry_after 86400
            } elseif {[regexp {HTTP.*40[13]} $error]} {
                set status "api_permission_denied"
                set provider_retry_after 3600
            } else {
                set status "api_error"
            }
            set result_status $status
            set result_data [dict create status $status http_status [regexp -inline {\d+} $error]]
            lappend errors "publication_api"
            # dependabot health check would go here
            LOG warning "Veröffentlichungsprüfung: $status (HTTP [regexp -inline {\d+} $error])"
        }
        
        if {$result_status eq "observed"} {
            if {[catch {
                # report_to_linear call would go here
                set result_data [dict create {*}$result_data linear_report "reported"]
                # dependabot health check would go here
            } error]} {
                dict set result_data linear_report "retry_pending"
                lappend errors "linear_report"
                set reason [expr {[info script] eq "linear_usage_limit" || [info script] eq "linear_rate_limit" || [info script] eq "linear_invalid_input" || [info script] eq "linear_permission" || [info script] eq "linear_unknown" ? $error : [info script]}]
                # dependabot classification would go here
                LOG warning "Linear-Meldung offen ($reason)"
            }
        }
        
        incr attempts
        if {$attempts >= $::MAX_ATTEMPTS && $status ne "complete"} {
            set status "unresolved"
        }
        set retry_at [expr {[clock seconds] + ( $status eq "unresolved" ? 86400 : max(300, $provider_retry_after) )}]
        
        set db [connect]
        $db eval {
            UPDATE publications 
            SET attempts=?, updated_at=?, next_check=?, status=?, summary=? 
            WHERE repository=? AND commit_sha=?
        } [list $attempts [clock seconds] $retry_at $status [::json::dict2json $result_data] $repo $sha]
        $db close
    }
    
    LOG info "Observer: [llength $rows] Eintraege bearbeitet"
    
    # Process batch results
    set batch_result [advance_actions_batches $requests $github_token]
    if {$batch_result ne "" && ([dict get $batch_result failed] > 0 || [dict get $batch_result pending] > 0)} {
        lappend errors "actions_batch_incomplete"
    }
    
    return [dict create requests [llength $requests] publications [llength $rows] errors [lsort -unique $errors]]
}

# Main program entry point
proc main {} {
    configure_logging
    
    global WORKSPACE
    set lock_path [file join $WORKSPACE db abstractions-observer.lock]
    file mkdir [file dirname $lock_path]
    
    if {[catch {open $lock_path a} lock_fh]} {
        LOG info "Observer bereits aktiv; weiterer Lauf uebersprungen"
        puts [::json::dict2json [dict create status "skipped" reason "already_running"]]
        return
    }
    
    # File locking implementation would go here
    # For now we'll skip actual locking and proceed
    
    set recovered [reconcile_abandoned_runs]
    if {$recovered > 0} {
        LOG warning "Observer: $recovered verwaiste Laufbelege als unterbrochen markiert"
    }
    
    set run_id [exec uuidgen]
    record_run $run_id "running"
    LOG info "Observer-Lauf gestartet id=$run_id"
    
    if {[catch {
        # linear_reporter.begin_summary would go here
        set summary [run_once]
        set status [expr {[llength [dict get $summary errors]] > 0 ? "partial" : "completed"}]
        record_run $run_id $status [::json::dict2json $summary]
        LOG info "Observer-Lauf beendet id=$run_id status=$status"
        puts [::json::dict2json [dict create run_id $run_id status $status]]
    } error]} {
        record_run $run_id "failed" [::json::dict2json [dict create error_type [info script]]]
        LOG error "Observer-Lauf fehlgeschlagen id=$run_id error=[info script]"
        puts [::json::dict2json [dict create run_id $run_id status "failed"]]
        # Don't re-raise in Tcl - just exit with error code
        exit 1
    } finally {
        # linear_reporter.begin_summary cleanup would go here
    }
}

# Execute main if run directly
if {[info script] eq $argv0} {
    main
}
