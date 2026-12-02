#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "b8b113892c7fc55035c80996dd3bcd7df151156a46458c65f40a267dbe3ed06a", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "perl6"}
# __init__.py — portiert nach perl6
# Quelle: python, OpenClaw@main:openclaw/__init__.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use v6;

# Module loading in Raku uses 'use' statements
# We'll create a module that exports the specified classes

unit module Gateway;

# Version information
our $VERSION = "0.1.0a1";

# In Raku, we'd typically load modules with 'use'
# But since we're porting the structure, we'll represent the imports conceptually
# The actual client and cluster modules would need to be implemented separately

# Exported symbols - in Raku we use 'is export' trait
# For now we'll just declare that these types would be exported
# The actual implementation would require the corresponding .pm6 files

# This represents the conceptual equivalent of the Python imports
# use Gateway::Client;  # Would contain GatewayClient class
# use Gateway::Cluster; # Would contain ClusterManager class

# In Raku, our module automatically exports what we mark as exportable
# The actual client and manager classes would need to be defined in their respective files
# and use 'is export' to be available when this module is used

# Export list equivalent
our @EXPORT = <GatewayClient ClusterManager>;

# Note: Actual implementation would require creating Gateway/Client.rakumod 
# and Gateway/Cluster.rakumod files with the respective classes marked as 'is export'
