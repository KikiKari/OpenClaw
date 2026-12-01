#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "bf59c509f749a4d282dd0bbab0c79348e178e40fa33425454576e7cb75079e03", "source_sha256": "f6c7bd2581ab63fdb19f7caaff8e9c362e279303a47e4efe1873b2e652a7fbc8", "target_language": "perl5"}
# generate-host-env-security-policy-swift.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/generate-host-env-security-policy-swift.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use JSON qw(decode_json);
use File::Spec;
use Cwd qw(realpath);
use File::Basename;

# Get command line arguments
my %args = map { $_ => 1 } @ARGV;
my $check_only = exists $args{'--check'};
my $write_mode = exists $args{'--write'} || !$check_only;

if ($check_only && exists $args{'--write'}) {
    print STDERR "Use either --check or --write, not both.\n";
    exit 1;
}

# Determine paths
my $script_path = realpath(__FILE__);
my $here = dirname($script_path);
my $repo_root = realpath(File::Spec->catdir($here, '..'));
my $policy_path = File::Spec->catfile($repo_root, 'src', 'infra', 'host-env-security-policy.json');
my $output_path = File::Spec->catfile($repo_root, 'apps', 'macos', 'Sources', 'OpenClaw', 'HostEnvSecurityPolicy.generated.swift');

# Read and parse policy file
open my $fh, '<:encoding(UTF-8)', $policy_path or die "Cannot read $policy_path: $!";
my $json_content = do { local $/; <$fh> };
close $fh;

my $raw_policy = decode_json($json_content);

# Load policy data (simplified version of loadHostEnvSecurityPolicy logic)
my $policy = {
    blockedInheritedKeys     => $raw_policy->{blockedInheritedKeys}     || [],
    blockedInheritedPrefixes => $raw_policy->{blockedInheritedPrefixes} || [],
    blockedKeys              => $raw_policy->{blockedKeys}              || [],
    blockedOverrideKeys      => $raw_policy->{blockedOverrideKeys}      || [],
    blockedOverridePrefixes  => $raw_policy->{blockedOverridePrefixes}  || [],
    blockedPrefixes          => $raw_policy->{blockedPrefixes}          || [],
};

# Helper function to render Swift string array
sub render_swift_string_array {
    my ($items) = @_;
    return join(",\n", map { "        \"$_\"" } @$items);
}

# Generate Swift code
my $generated = <<'EOF';
// Generated file. Do not edit directly.
// Source: src/infra/host-env-security-policy.json
// Regenerate: node scripts/generate-host-env-security-policy-swift.mjs --write

import Foundation

enum HostEnvSecurityPolicy {
    static let blockedInheritedKeys: Set<String> = [
EOF
$generated .= render_swift_string_array($policy->{blockedInheritedKeys}) . "\n";
$generated .= <<'EOF';
    ]

    static let blockedInheritedPrefixes: [String] = [
EOF
$generated .= render_swift_string_array($policy->{blockedInheritedPrefixes}) . "\n";
$generated .= <<'EOF';
    ]

    static let blockedKeys: Set<String> = [
EOF
$generated .= render_swift_string_array($policy->{blockedKeys}) . "\n";
$generated .= <<'EOF';
    ]

    static let blockedOverrideKeys: Set<String> = [
EOF
$generated .= render_swift_string_array($policy->{blockedOverrideKeys}) . "\n";
$generated .= <<'EOF';
    ]

    static let blockedOverridePrefixes: [String] = [
EOF
$generated .= render_swift_string_array($policy->{blockedOverridePrefixes}) . "\n";
$generated .= <<'EOF';
    ]

    static let blockedPrefixes: [String] = [
EOF
$generated .= render_swift_string_array($policy->{blockedPrefixes}) . "\n";
$generated .= <<'EOF';
    ]
}
EOF

# Read current file content if it exists
my $current = '';
if (-f $output_path) {
    open my $in_fh, '<:encoding(UTF-8)', $output_path or die "Cannot read $output_path: $!";
    $current = do { local $/; <$in_fh> };
    close $in_fh;
} else {
    $current = undef;
}

# Check mode
if ($check_only) {
    if (defined $current && $current eq $generated) {
        my $relative_path = File::Spec->abs2rel($output_path, $repo_root);
        print "OK $relative_path\n";
        exit 0;
    }
    
    my $relative_path = File::Spec->abs2rel($output_path, $repo_root);
    print STDERR "Out of date $relative_path.\n";
    print STDERR "Run: node scripts/generate-host-env-security-policy-swift.mjs --write\n";
    exit 1;
}

# Write mode
if ($write_mode) {
    if (!defined $current || $current ne $generated) {
        open my $out_fh, '>:encoding(UTF-8)', $output_path or die "Cannot write $output_path: $!";
        print $out_fh $generated;
        close $out_fh;
    }
    
    my $relative_path = File::Spec->abs2rel($output_path, $repo_root);
    print "Wrote $relative_path\n";
}
