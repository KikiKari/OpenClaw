#!/usr/bin/env tcl8.6
# abstraction-provenance: {"artifact_sha256": "37fe866c14ea858a4a418b45f079942957bc2082179fd272997b1ed563891aa9", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "tcl"}
# abstractions-manager-cron.sh — portiert nach tcl
# Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

package require fcntl
package require fileutil

set envPath "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin"
setenv PATH $envPath

set envFile "/home/openclaw/.openclaw/.env"
setenvs [file read $envFile]

if {[llength $envs] == 0} {
    error "Umweltdatei nicht gefunden oder leer"
}

set openRouterApiKey ""
foreach line $envs {
    if {$line eq "OPENROUTER_API_KEY="} {
        set openRouterApiKey [lindex $line end]
        break
    }
}
if {$openRouterApiKey eq ""} {
    error "OPENROUTER_API_KEY fehlt"
}

set githubToken ""
foreach line $envs {
    if {$line eq "GITHUB_TOKEN="} {
        set githubToken [lindex $line end]
        break
    } elseif {$line eq "GH_TOKEN="} {
        set githubToken [lindex $line end]
        break
    } elseif {$line eq "GH_ACCESS_TOKEN="} {
        set githubToken [lindex $line end]
        break
    }
}

set lockFile "/home/openclaw/.openclaw/locks/abstractions-manager.lock"
set scriptPath "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py"

if {$githubToken eq ""} {
    error "GITHUB_TOKEN, GH_TOKEN oder GH_ACCESS_TOKEN fehlt"
}

exec /usr/bin/flock --wait 900 $lockFile /usr/bin/python3 $scriptPath "$@"
