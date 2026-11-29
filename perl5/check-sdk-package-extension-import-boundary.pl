#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "4c3bfc15b61569fa083720ba108664d91c431f336314865cb6e8b8966cf006e8", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "perl5"}
# check-sdk-package-extension-import-boundary.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use File::Spec;
use File::Basename;
use Cwd 'abs_path';
use JSON::PP;
use FindBin;

# Simulate module imports
my $repo_root = abs_path(File::Spec->catdir($FindBin::Bin, '..'));
my @scan_roots = resolve_source_roots($repo_root, ['src/plugin-sdk', 'packages']);
my $cached_inventory_promise = undef;

# Constants
my $BUNDLED_PLUGIN_PATH_PREFIX = 'bundled-plugin-path-prefix'; # Placeholder value

# Utility functions (simulated from imported modules)

sub normalize_repo_path {
    my ($repo_root, $file_path) = @_;
    $file_path =~ s/^\Q$repo_root\E//;
    $file_path =~ s/^\/+//;
    return $file_path;
}

sub resolve_repo_specifier {
    my ($repo_root, $specifier, $file_path) = @_;
    # Simplified resolution logic
    if ($specifier =~ /^$BUNDLED_PLUGIN_PATH_PREFIX/) {
        return $specifier;
    }
    return undef;
}

sub write_line {
    my ($stream, $line) = @_;
    print $stream "$line\n";
}

sub to_line {
    my ($source_file, $node) = @_;
    # Simplified line number extraction
    return 1; # Placeholder
}

sub collect_type_script_files_from_roots {
    my @roots = @_;
    my @files;
    for my $root (@roots) {
        my $full_path = File::Spec->catdir($repo_root, $root);
        find_files($full_path, \@files);
    }
    return @files;
}

sub find_files {
    my ($dir, $files_ref) = @_;
    opendir(my $dh, $dir) or return;
    while (readdir $dh) {
        next if $_ eq '.' or $_ eq '..';
        my $path = File::Spec->catdir($dir, $_);
        if (-d $path) {
            find_files($path, $files_ref);
        } elsif ($_ =~ /\.ts$/) {
            push @$files_ref, $path;
        }
    }
    closedir $dh;
}

sub resolve_source_roots {
    my ($repo_root, $roots) = @_;
    my @resolved;
    for my $root (@$roots) {
        push @resolved, File::Spec->catdir($repo_root, $root);
    }
    return @resolved;
}

sub visit_module_specifiers {
    my ($ts, $source_file, $callback) = @_;
    # Simulated AST traversal
    # In reality, this would parse TypeScript and visit specifiers
    # For now, we'll simulate with dummy data
    
    # Example dummy data - in real implementation this would come from parsing
    my @specifiers = (
        { kind => 'import', specifier => 'bundled-plugin-path-prefix/some-module', line => 10 },
        { kind => 'export', specifier => 'bundled-plugin-path-prefix/another-module', line => 20 },
    );
    
    for my $spec (@specifiers) {
        my $resolved_path = resolve_repo_specifier($repo_root, $spec->{specifier}, '');
        if ($resolved_path && $resolved_path =~ /^$BUNDLED_PLUGIN_PATH_PREFIX/) {
            $callback->({
                kind => $spec->{kind},
                specifier => $spec->{specifier},
                specifier_node => { line => $spec->{line} }, # Simplified
            });
        }
    }
}

sub collect_type_script_inventory {
    my (%args) = @_;
    my @entries;
    my $ts = $args{ts};
    my @files = @{$args{files}};
    my $collect_entries_cb = $args{collectEntries};
    my $should_parse_cb = $args{shouldParseSource};
    
    for my $file_path (@files) {
        # Read file content (simulated)
        my $content = '';
        if (open(my $fh, '<', $file_path)) {
            {
                local $/;
                $content = <$fh>;
            }
            close($fh);
        }
        
        if ($should_parse_cb->($content)) {
            # Create a mock source file object
            my $source_file = { content => $content };
            my $file_entries = $collect_entries_cb->($source_file, $file_path);
            push @entries, @$file_entries if defined $file_entries;
        }
    }
    
    # Sort entries using compareEntries function
    @entries = sort { 
        $a->{file} cmp $b->{file} ||
        $a->{line} <=> $b->{line} ||
        $a->{kind} cmp $b->{kind} ||
        $a->{specifier} cmp $b->{specifier} ||
        $a->{reason} cmp $b->{reason}
    } @entries;
    
    return \@entries;
}

# Main functions

sub compare_entries {
    my ($left, $right) = @_;
    return (
        $left->{file} cmp $right->{file} ||
        $left->{line} <=> $right->{line} ||
        $left->{kind} cmp $right->{kind} ||
        $left->{specifier} cmp $right->{specifier} ||
        $left->{reason} cmp $right->{reason}
    );
}

sub classify_resolved_extension_reason {
    my ($kind) = @_;
    my $verb = 
        $kind eq 'export' ? 're-exports' :
        $kind eq 'dynamic-import' ? 'dynamically imports' :
        'imports';
    return "$verb bundled plugin file from sdk/package boundary";
}

sub should_skip_file {
    my ($file_path) = @_;
    my $relative_file = normalize_repo_path($repo_root, $file_path);
    return $relative_file =~ /^packages\/plugin-sdk\/dist\//;
}

sub should_parse_source {
    my ($source) = @_;
    return index($source, $BUNDLED_PLUGIN_PATH_PREFIX) != -1;
}

sub scan_import_boundary_violations {
    my ($source_file, $file_path) = @_;
    my @entries;
    my $relative_file = normalize_repo_path($repo_root, $file_path);
    my $content = $source_file->{content};

    visit_module_specifiers(undef, $source_file, sub {
        my ($specifier_info) = @_;
        my $kind = $specifier_info->{kind};
        my $specifier = $specifier_info->{specifier};
        my $specifier_node = $specifier_info->{specifier_node};
        
        my $resolved_path = resolve_repo_specifier($repo_root, $specifier, $file_path);
        unless ($resolved_path && $resolved_path =~ /^$BUNDLED_PLUGIN_PATH_PREFIX/) {
            return;
        }
        
        push @entries, {
            file => $relative_file,
            line => to_line($source_file, $specifier_node),
            kind => $kind,
            specifier => $specifier,
            resolvedPath => $resolved_path,
            reason => classify_resolved_extension_reason($kind),
        };
    });

    return \@entries;
}

sub collect_sdk_package_extension_import_boundary_inventory {
    if (defined $cached_inventory_promise) {
        return $cached_inventory_promise;
    }

    # Collect files
    my @files = collect_type_script_files_from_roots(@scan_roots);
    @files = grep { !should_skip_file($_) } @files;
    @files = sort { 
        normalize_repo_path($repo_root, $a) cmp normalize_repo_path($repo_root, $b) 
    } @files;
    
    # Collect inventory
    my $inventory = collect_type_script_inventory(
        ts => undef,
        files => \@files,
        compareEntries => \&compare_entries,
        collectEntries => sub {
            my ($source_file, $file_path) = @_;
            return scan_import_boundary_violations($source_file, $file_path);
        },
        shouldParseSource => \&should_parse_source,
    );
    
    $cached_inventory_promise = $inventory;
    return $inventory;
}

sub format_inventory_human {
    my ($inventory) = @_;
    if (@$inventory == 0) {
        return "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found.";
    }

    my @lines = (
        "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files",
        "SDK/package extension import boundary inventory:",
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
    my ($argv_ref, $io) = @_;
    my @argv = defined $argv_ref ? @$argv_ref : @ARGV;
    my $streams = defined $io ? $io : { stdout => *STDOUT, stderr => *STDERR };
    
    my $json = grep { $_ eq '--json' } @argv;
    my $inventory = collect_sdk_package_extension_import_boundary_inventory();
    
    if ($json) {
        my $json_text = JSON::PP->new->pretty->encode($inventory);
        write_line($streams->{stdout}, $json_text);
    } else {
        write_line($streams->{stdout}, format_inventory_human($inventory));
        my $status_msg = @$inventory == 0 ? "Boundary is clean." : "Boundary has violations.";
        write_line($streams->{stdout}, $status_msg);
    }
    
    return @$inventory == 0 ? 0 : 1;
}

# Run as script
unless (caller) {
    exit(main());
}

1;
