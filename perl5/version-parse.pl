# abstraction-provenance: {"artifact_sha256": "fbea04fbde689e61618f4fd742e46f540a37217e0f1ed2f5ec26b958e18d6fea", "source_sha256": "d6ffc14d28affe18f7eaecd6eabe352328662e9c6591c782d45b5177cbcb1ce5", "target_language": "perl5"}
# version-parse.sh — portiert nach perl5
# Quelle: shell, Manager: version-parse.sh
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Spec;

sub extract_openclaw_semver {
    my ($raw) = @_;
    $raw //= '';
    
    # Remove carriage returns and extract the semantic version pattern
    my $cleaned = $raw;
    $cleaned =~ s/\r//g;
    
    # Use regex to find the version string matching the OpenCLaw semver format
    # v?[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z]+(\.[0-9A-Za-z]+)*)?(\+[0-9A-Za-z.-]+)?
    my $match = $cleaned =~ /(v?[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z]+(\.[0-9A-Za-z]+)*)?(\+[0-9A-Za-z.-]+)?)/;
    
    if ($match) {
        return $1; # Return the captured group (without leading 'v' if present in capture, but logic below handles stripping)
    } else {
        return '';
    }
}

sub quiet_npm {
    my @args = @_;
    
    # Construct the command with all flags to suppress output and notifications
    my $cmd = "npm";
    push @$cmd, '--loglevel=error';
    push @$cmd, '--logs-max=0';
    push @$cmd, '--no-update-notifier';
    push @$cmd, '--no-fund';
    push @$cmd, '--no-audit';
    push @$cmd, '--no-progress';
    
    # Execute the command with all arguments
    system(@$cmd);
}

# Example usage if script is run directly (optional, based on typical shell scripts)
if ($0 =~ m{^extract_openclaw_semver\b}) {
    my $version = extract_openclaw_semver(shift @ARGV);
    print "$version\n";
} elsif ($0 =~ m{^quiet_npm\b}) {
    quiet_npm(@ARGV);
}
