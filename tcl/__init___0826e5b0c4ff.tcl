#!/usr/bin/env tclsh
# abstraction-provenance: {"artifact_sha256": "bfaf3c99c7e1c17fe67db1688424539b1cddbc5b61bb65923b9ddca5c95b3e5c", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "tcl"}
# __init__.py — portiert nach tcl
# Quelle: python, OpenClaw@main:openclaw/__init__.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Tcl does not have a direct equivalent to Python's __init__.py module system.
# However, we can simulate the behavior by sourcing the required files and
# setting up the namespace accordingly.

# In Tcl, we typically don't have relative imports in the same way as Python.
# We'll assume that client.tcl and cluster.tcl are in the same directory
# or in the Tcl auto_path.

# Source the client and cluster modules
if {[info exists ::gateway_client_loaded] == 0} {
    if {[catch {source [file join [file dirname [info script]] client.tcl]} err]} {
        error "Failed to load client.tcl: $err"
    }
    set ::gateway_client_loaded 1
}

if {[info exists ::cluster_manager_loaded] == 0} {
    if {[catch {source [file join [file dirname [info script]] cluster.tcl]} err]} {
        error "Failed to load cluster.tcl: $err"
    }
    set ::cluster_manager_loaded 1
}

# Set version information
set ::gateway_version "0.1.0a1"

# Define what is exported (similar to __all__)
# In Tcl, we typically don't restrict what's available from a package,
# but we can create a list of public commands for documentation purposes
set ::gateway_exports [list GatewayClient ClusterManager]

# Package definition for Tcl's package management system
package provide gateway $__gateway_version
