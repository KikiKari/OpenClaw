#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "8e8b5236fe838bc07c2d051a2861bf4b6c3af0019f3306a08894651dbf418d83", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "tcl"}
# Update-ModelChains.ps1 — portiert nach tcl
# Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
# Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

# Run in an administrative PowerShell on the Windows Docker host.
# Updates both running containers.

package require Tcl 8.6
package require http
package require json
package require fileutil
package require sha256

# --- Configuration ---
set revision "b75cb5653e29c7af7532473274d024e3f095a616"
set expected "ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea"
set directory [file join $::env(LOCALAPPDATA) "AbstractionManager" "model-chains"]
file mkdir $directory

set updater [file join $directory "update-model-chains.py"]

# Download updater script
set url "https://raw.githubusercontent.com/KikiKari/OpenClaw/$revision/abstraction-manager/container/update-model-chains.py"
if {[catch {
    http::config -useragent "Tcl/8.6"
    set token [http::geturl $url -binary true]
    set data [http::data $token]
    http::cleanup $token
    set f [open $updater "wb"]
    fconfigure $f -translation binary
    puts -nonewline $f $data
    close $f
} err]} {
    error "Failed to download updater: $err"
}

# Verify checksum
if {[catch {
    set hash [sha256::sha256 -file $updater]
    string tolower $hash
} err]} {
    error "Failed to compute checksum: $err"
}
if {$hash ne $expected} {
    error "Updater checksum mismatch."
}

# --- Helper: execute docker command ---
proc docker {args} {
    set cmd [list exec docker {*}$args]
    if {[catch $cmd result options]} {
        set code [dict get $options -errorcode]
        set msg [dict get $options -errorinfo]
        if {[string match "*exit code*" $msg] || [string match "*non-zero*" $msg]} {
            error "Docker failed: $args" $code $msg
        } else {
            error $msg $code $msg
        }
    }
    return $result
}

# --- Main logic ---
set targets [list "openclaw-node" "abstractions-manager"]
set containers {}

foreach name $targets {
    # Inspect container
    set inspectOutput [docker inspect $name]
    if {[catch {json::json2dict $inspectOutput} info]} {
        error "Failed to parse inspect output for $name: $info"
    }
    set info [lindex $info 0]

    # Check if running
    if {![dict exists $info State] || ![dict get $info State running]} {
        error "$name is not running. Start the existing container and rerun."
    }

    # Find Python interpreter
    set pythonCmd [docker exec $name sh -c "command -v python3 || command -v python"]
    if {$pythonCmd eq ""} {
        error "No Python in $name; nothing has been changed."
    }
    set pythonCmd [string trim [lindex [split $pythonCmd "\n"] 0]]

    # Store info
    dict set containers $name Info $info
    dict set containers $name Python $pythonCmd

    # Copy updater to container
    docker cp $updater "${name}:/tmp/update-model-chains.py"

    # Validate container
    set python [dict get $containers $name Python]
    set validateCmd [list docker exec --user 0 $name $python /tmp/update-model-chains.py]
    set result [eval $validateCmd]
    puts $result
}

foreach name $targets {
    set info [dict get $containers $name Info]
    set python [dict get $containers $name Python]

    # Apply updates
    set applyCmd [list docker exec --user 0 $name $python /tmp/update-model-chains.py --apply]
    set result [eval $applyCmd]
    puts $result

    # Copy report back
    set reportPath [file join $directory "$name-models.json"]
    docker cp "${name}:/tmp/abstraction-model-update.json" $reportPath

    # Parse report
    if {[catch {set report [json::json2dict [fileutil::cat $reportPath]]} err]} {
        error "Failed to parse report for $name: $err"
    }

    # Prepare build directory
    set build [file join $directory "$name-image"]
    file mkdir $build

    # Build Dockerfile
    set dockerfile [list "FROM [dict get $info Image]"]
    set index 0
    foreach file $report {
        if {[dict exists $file backup]} {
            set backupPath [file join $directory "$name-backup-$index.py"]
            docker cp "${name}:[dict get $file backup]" $backupPath
        }

        # Check if file is mounted
        set mounted false
        if {[dict exists $info Mounts]} {
            set mounts [dict get $info Mounts]
            foreach mount $mounts {
                set dest [dict get $mount Destination]
                set path [dict get $file path]
                if {$path eq $dest || [string match "${dest}/*" $path] || [string match "${dest}/*" "$path/"]} {
                    set mounted true
                    break
                }
            }
        }

        if {!$mounted} {
            set localName "model-$index.py"
            set localPath [file join $build $localName]
            docker cp "${name}:[dict get $file path]" $localPath

            set copyPaths [list $localName [dict get $file path]]
            set copyJson [json::json2dict [json::json -compact -indent none -pretty false -data $copyPaths]]
            lappend dockerfile "COPY --chown=[dict get $file uid]:[dict get $file gid] --chmod=[dict get $file mode] $copyJson"
        }
        incr index
    }

    if {[llength $dockerfile] > 1} {
        set imageTag "local/${name}:model-chains-[string range $expected 0 11]"
        set dockerfilePath [file join $build Dockerfile]
        fileutil::writeFile $dockerfilePath [join $dockerfile \n] [encoding convertto utf-8]

        # Build image
        set buildCmd [list docker build --pull=false --tag $imageTag $build]
        set result [eval $buildCmd]
        puts $result
        puts "Image for future recreation: $imageTag"
        puts "Use this image in the existing Compose/start configuration; current volume contents and container files are already updated."
    }

    # Recheck before restart
    set idleCmd [list docker exec --user 0 $name $python /tmp/update-model-chains.py --idle]
    if {[catch {eval $idleCmd} result] || [catch {set exitCode $::errorCode}]} {
        # Fallback: check exit code manually
        set exitCode 1
    }
    # Try to get exit code from last command
    if {[catch {exec sh -c "docker exec --user 0 $name $python /tmp/update-model-chains.py --idle; echo \$?"} output]} {
        # If exec fails, assume non-zero exit
        set exitCode 1
    } else {
        set exitCode [expr {[lindex [split $output "\n"] end] == 0 ? 0 : 1}]
    }

    if {$exitCode == 0} {
        docker restart --timeout 30 $name
    } elseif {$exitCode == 3} {
        puts "$name has active work; it will load the updated Python modules on its next worker/manager process. No restart performed."
    } else {
        error "Could not recheck $name before restart."
    }

    # Final validation
    set finalCmd [list docker exec --user 0 $name $python /tmp/update-model-chains.py]
    set result [eval $finalCmd]
    puts $result
}

# Smoke tests
foreach name $targets {
    set python [dict get $containers $name Python]
    set smokeCmd [list docker exec --user 0 $name $python /tmp/update-model-chains.py --smoke]
    set result [eval $smokeCmd]
    puts $result
}

puts "Reports: $directory"
puts "No model weights were removed. The Windows Companion app was not modified."
