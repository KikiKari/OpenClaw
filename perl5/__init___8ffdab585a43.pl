#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "d25a34a063f73f71726911c60c0498ed3f0f27c9e3a19afff1667ce4ef790c53", "source_sha256": "88fbcda88e25b0a38b674d52fb246c3b91c66a08da5e4322085901c6ac8c9a99", "target_language": "perl5"}
# __init__.py — portiert nach perl5
# Quelle: python, OpenClaw@main:openclaw/__init__.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# Perl doesn't have a direct equivalent to Python's __init__.py,
# but we can simulate the behavior using modules and packages.

# In Perl, we would typically organize this as a package.
# The version and export information would be handled differently.

# Version information (equivalent to __version__)
our $VERSION = "0.1.0a1";

# Export information (equivalent to __all__)
# In Perl, we'd typically use @EXPORT or @EXPORT_OK from Exporter module
# For simplicity, we'll just define what would be exported
our @EXPORT = qw(GatewayClient ClusterManager);

# In Python, these are relative imports:
# from .client import GatewayClient
# from .cluster import ClusterManager

# In Perl, we'd do something like:
require GatewayClient;
require ClusterManager;

# Note: In a real Perl implementation, you would use:
# use parent 'Exporter';
# and properly set up the export mechanism

1; # Equivalent to Python's module execution success
