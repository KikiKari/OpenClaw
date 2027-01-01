#!/usr/bin/env tclsh8.6
# abstraction-provenance: {"artifact_sha256": "ac05a07da71e3fd4345e6f5f2da13bb6e551d38bcb394a17d6cb44a43b6a980f", "source_sha256": "a8f632b705e82ee3f3dfc00972780ca43fc083d62c1b5cbe9de55545118c0768", "target_language": "tcl"}
# import-linear-openclaw-key.py — portiert nach tcl
# Quelle: python, Manager: import-linear-openclaw-key.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# Store the separately supplied OpenClaw Linear key without exposing it.
set value [lindex [split $env(IMPORT_LINEAR_OPENCLAW) " "] 0]
if {$value eq "" || ![string match lin_api_* $value]} {
    exit -1 "A valid-looking Linear key was not supplied; nothing imported."
}
set result [exec openclaw secrets store set LINEAR_OPENCLAW_API --kind secret --allow-host api.linear.app --value-file -]
if {$result != ""} {
    exit -1 "Import failed; value withheld."
}
puts "Stored LINEAR_OPENCLAW_API with Linear host restriction."
