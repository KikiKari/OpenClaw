#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "1bb2530da045a62d55656e57dab513be987dd8ec167b4729df0578e6423c285e", "source_sha256": "f01a1a7ac46054c631b27d8f3e127238ed7417a0fe38ecb59857573bd355603f", "target_language": "perl5"}
# guard-inventory-utils.mjs — portiert nach perl5
# Quelle: javascript, Manager: guard-inventory-utils.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Path qw(make_path);
use Getopt::Long;
use Exception::Class;

# Perl does not have native support for TypeScript parsing, so we simulate
# the behavior with stubs where necessary. In a real scenario, you'd use
# a proper TypeScript parser or integrate with Node.js via IPC.

# Simulated cache for parsed TypeScript source files
my %parsed_type_script_source_cache;

# Normalize repository path: convert OS-specific separators to forward slashes
sub normalize_repo_path {
    my ($repo_root, $file_path) = @_;
    $file_path =~ s{^$repo_root/?}{};  # strip repo_root prefix
    $file_path =~ s{[\\/]}{/}g;        # normalize separators
    $file_path =~ s{^/}{};             # remove leading slash if any
    return $file_path;
}

# Resolve repository specifier (relative, absolute, or external)
sub resolve_repo_specifier {
    my ($repo_root, $specifier, $importer_file) = @_;
    if ($specifier =~ /^\./) {
        my $resolved = $specifier;
        $resolved =~ s{^\./}{};
        $resolved = File::Spec->catdir(File::Spec->dirname($importer_file), $resolved);
        return normalize_repo_path($repo_root, $resolved);
    }
    elsif ($specifier =~ m{^/}) {
        return normalize_repo_path($repo_root, $specifier);
    }
    else {
        return undef;
    }
}

# Stub: visit module specifiers in a TypeScript source file
# In real use, this would interface with a TypeScript parser (e.g., via IPC or XS)
sub visit_module_specifiers {
    my ($ts, $source_file, $visit) = @_;
    # Since we cannot parse TypeScript here, this is a no-op stub.
    # In production, you'd implement actual AST traversal.
    return;
}

# Diff two inventory arrays, returning missing and unexpected entries
sub diff_inventory_entries {
    my ($expected, $actual, $compare_entries) = @_;
    my %expected_keys = map { $_ => 1 } @$expected;
    my %actual_keys   = map { $_ => 1 } @$actual;

    my @missing   = grep { !$actual_keys{$_} } @$expected;
    my @unexpected = grep { !$expected_keys{$_} } @$actual;

    @missing   = sort { $compare_entries->($a, $b) } @missing   if $compare_entries;
    @unexpected = sort { $compare_entries->($a, $b) } @unexpected if $compare_entries;

    return {
        missing   => \@missing,
        unexpected => \@unexpected,
    };
}

# Write a line to a stream (filehandle)
sub write_line {
    my ($stream, $text) = @_;
    print $stream "$text\n";
}

# Stub: collect TypeScript inventory (requires external TypeScript tooling)
sub collect_type_script_inventory {
    my (%params) = @_;
    my @inventory;
    my $script_kind = $params{scriptKind} // 'TS';

    for my $file_path (@{$params{files}}) {
        my $cache_key = "$script_kind:$file_path";
        my $source_file = $parsed_type_script_source_cache{$cache_key};

        unless ($source_file) {
            open my $fh, '<:encoding(UTF-8)', $file_path or die "Cannot open $file_path: $!";
            my $source = do { local $/; <$fh> };
            close $fh;

            if (exists $params{shouldParseSource} && !$params{shouldParseSource}->($source, $file_path)) {
                next;
            }

            # In real implementation, call TypeScript compiler API here.
            # For now, simulate with a placeholder object.
            $source_file = {
                fileName => $file_path,
                text     => $source,
                kind     => 'SourceFile',
            };
            $parsed_type_script_source_cache{$cache_key} = $source_file;
        }

        my @entries = $params{collectEntries}->($source_file, $file_path);
        push @inventory, @entries;
    }

    my @sorted = @inventory;
    if (exists $params{compareEntries}) {
        @sorted = sort { $params{compareEntries}->($a, $b) } @sorted;
    }
    return \@sorted;
}

# Run baseline inventory check
sub run_baseline_inventory_check {
    my (%params) = @_;

    my $io = $params{io} // {
        stdout => *STDOUT{IO},
        stderr => *STDERR{IO},
    };

    my $json = grep { $_ eq '--json' } @ARGV;

    my $actual   = $params{collectActual}->();
    my $expected = $params{readExpected}->();
    my $diff     = $params{diffInventory}->($expected, $actual);

    my $matches_baseline = scalar(@{$diff->{missing}}) == 0 && scalar(@{$diff->{unexpected}}) == 0;

    if ($json) {
        write_line($io->{stdout}, JSON::PP->new->pretty->canonical->encode($actual));
    }
    else {
        write_line($io->{stdout}, $params{formatInventoryHuman}->($actual));
        write_line(
            $io->{stdout},
            $matches_baseline
            ? "Baseline matches (" . scalar(@$actual) . " entries)."
            : "Baseline mismatch (" . scalar(@{$diff->{unexpected}}) . " unexpected, " . scalar(@{$diff->{missing}}) . " missing)."
        );

        unless ($matches_baseline) {
            if (@{$diff->{unexpected}}) {
                write_line($io->{stderr}, "Unexpected entries:");
                for my $entry (@{$diff->{unexpected}}) {
                    write_line($io->{stderr}, "- " . $params{formatEntry}->($entry));
                }
            }
            if (@{$diff->{missing}}) {
                write_line($io->{stderr}, "Missing baseline entries:");
                for my $entry (@{$diff->{missing}}) {
                    write_line($io->{stderr}, "- " . $params{formatEntry}->($entry));
                }
            }
        }
    }

    return $matches_baseline ? 0 : 1;
}

1;  # End of module
__END__
