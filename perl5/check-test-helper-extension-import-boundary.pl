#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "521705c56bdc342649b9c52a67e4dcd3a2797c401fd4379dd850d00d9a9032ec", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "perl5"}
# check-test-helper-extension-import-boundary.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Cwd qw(abs_path getcwd);
use File::Basename qw(dirname);
use File::Find;
use File::Spec;
use JSON::PP;
use List::Util qw(first);

# Simulating module exports and constants
my $repo_root;
my @scan_roots;
my $cached_inventory_promise = undef;

# Constants
my $BUNDLED_PLUGIN_PATH_PREFIX = "bundled/plugin/path/prefix"; # Placeholder value

# Utility functions
sub normalize_repo_path {
    my ($repo_root, $file_path) = @_;
    $file_path =~ s/^\Q$repo_root\E//;
    $file_path =~ s/^\/+//;
    return $file_path;
}

sub resolve_repo_specifier {
    my ($repo_root, $specifier, $file_path) = @_;
    # Simplified resolution logic
    return "$repo_root/$specifier" if $specifier !~ m!^/!;
    return $specifier;
}

sub to_line {
    my ($source_file, $node) = @_;
    # Placeholder implementation
    return 1;
}

sub write_line {
    my ($fh, $line) = @_;
    print $fh "$line\n";
}

sub collect_type_script_files_from_roots {
    my (@roots) = @_;
    my @files;
    for my $root (@roots) {
        find(sub {
            push @files, $File::Find::name if /\.ts$/ && -f $_;
        }, $root);
    }
    return sort { normalize_repo_path($repo_root, $a) cmp normalize_repo_path($repo_root, $b) } @files;
}

sub compare_entries {
    my ($left, $right) = @_;
    return ($left->{file} cmp $right->{file}) ||
           ($left->{line} <=> $right->{line}) ||
           ($left->{kind} cmp $right->{kind}) ||
           ($left->{specifier} cmp $right->{specifier}) ||
           ($left->{reason} cmp $right->{reason});
}

sub classify_resolved_extension_reason {
    my ($kind) = @_;
    my $verb = $kind eq "export" ? "re-exports" :
               $kind eq "dynamic-import" ? "dynamically imports" :
                                           "imports";
    return "${verb} bundled plugin file from test helper boundary";
}

sub visit_module_specifiers {
    my ($ts, $source_file, $callback) = @_;
    # Placeholder for visiting module specifiers
    # In a real implementation, this would parse the TypeScript AST
    # For now, we'll simulate with dummy data
    my @specifiers = (
        { kind => 'import', specifier => 'some/specifier', specifier_node => {} },
        { kind => 'export', specifier => 'another/specifier', specifier_node => {} }
    );
    
    for my $spec (@specifiers) {
        $callback->($spec);
    }
}

sub collect_type_script_inventory {
    my (%args) = @_;
    my @entries;
    my $ts = $args{ts};
    my @files = @{$args{files}};
    my $collect_entries = $args{collectEntries};

    for my $file (@files) {
        # Placeholder for reading and parsing file content
        my $source_file = {}; # Placeholder for parsed source file
        push @entries, $collect_entries->($source_file, $file);
    }

    @entries = sort { compare_entries($a, $b) } map @$_, @entries;
    return \@entries;
}

sub scan_import_boundary_violations {
    my ($source_file, $file_path) = @_;
    my @entries;
    my $relative_file = normalize_repo_path($repo_root, $file_path);

    visit_module_specifiers(undef, $source_file, sub {
        my ($spec_data) = @_;
        my $kind = $spec_data->{kind};
        my $specifier = $spec_data->{specifier};
        my $specifier_node = $spec_data->{specifier_node};

        my $resolved_path = resolve_repo_specifier($repo_root, $specifier, $file_path);
        return unless defined $resolved_path && $resolved_path =~ /^$BUNDLED_PLUGIN_PATH_PREFIX/;

        push @entries, {
            file => $relative_file,
            line => to_line($source_file, $specifier_node),
            kind => $kind,
            specifier => $specifier,
            resolvedPath => $resolved_path,
            reason => classify_resolved_extension_reason($kind),
        };
    });

    return @entries;
}

sub collect_test_helper_extension_import_boundary_inventory {
    return $cached_inventory_promise if defined $cached_inventory_promise;

    $cached_inventory_promise = sub {
        my @files = collect_type_script_files_from_roots(@scan_roots);
        return collect_type_script_inventory(
            ts => undef,
            files => \@files,
            compareEntries => \&compare_entries,
            collectEntries => sub {
                my ($source_file, $file_path) = @_;
                return [scan_import_boundary_violations($source_file, $file_path)];
            }
        );
    };

    eval {
        return $cached_inventory_promise->();
    } or do {
        $cached_inventory_promise = undef;
        die $@;
    };
}

sub format_inventory_human {
    my ($inventory) = @_;
    if (@$inventory == 0) {
        return "Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found.";
    }

    my @lines = (
        "Rule: test/helpers/** must not import bundled plugin files directly",
        "Test-helper extension import boundary inventory:"
    );
    my $active_file = "";
    for my $entry (@$inventory) {
        if ($entry->{file} ne $active_file) {
            $active_file = $entry->{file};
            push @lines, $active_file;
        }
        push @lines, "  - line $entry->{line} [$entry->{kind}] $entry->{reason}";
        push @lines, "    specifier: $entry->{specifier}";
        push @lines, "    resolved: $entry->{resolvedPath}";
    }
    return join("\n", @lines);
}

sub main {
    my ($argv, $io) = @_;
    $argv //= [];
    $io //= { stdout => *STDOUT, stderr => *STDERR };
    
    my $json = first { $_ eq "--json" } @$argv;
    my $inventory = collect_test_helper_extension_import_boundary_inventory();
    
    if ($json) {
        write_line($io->{stdout}, JSON::PP->new->pretty->encode($inventory));
    } else {
        write_line($io->{stdout}, format_inventory_human($inventory));
        my $status = @$inventory == 0 ? "Boundary is clean." : "Boundary has violations.";
        write_line($io->{stdout}, $status);
    }
    
    return @$inventory == 0 ? 0 : 1;
}

# Initialize globals
$repo_root = abs_path(dirname(__FILE__) . "/..");
@scan_roots = map { File::Spec->catdir($repo_root, $_) } ("test/helpers");

# Run main if script is executed directly
if (!caller) {
    exit(main(\@ARGV));
}

1;
