#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "fe36ac893511fe8803f08d285f38ed7a7e69736e9859b334a51cc5444a1ea605", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "perl5"}
# check-plugin-sdk-subpath-exports.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use open qw(:std :utf8);
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Find qw(find);
use File::Spec;
use JSON::PP qw(decode_json);
use List::Util qw(any);

# Simulate TypeScript AST functionality with regex-based parsing
# This is a simplified approach since Perl doesn't have direct access to TypeScript compiler API

my $script_dir = dirname(__FILE__);
my $repo_root = abs_path("$script_dir/..");

# Define scan roots similar to JavaScript version
my @scan_roots = map { abs_path(File::Spec->catdir($repo_root, $_)) } qw(src extensions scripts test);

# Read package exports
sub read_package_exports {
    my $package_json_path = File::Spec->catfile($repo_root, 'package.json');
    open my $fh, '<:encoding(UTF-8)', $package_json_path or die "Cannot read $package_json_path: $!";
    local $/;
    my $content = <$fh>;
    close $fh;
    
    my $package_json = decode_json($content);
    my %exports_set;
    
    if (exists $package_json->{exports}) {
        for my $key (keys %{$package_json->{exports}}) {
            if ($key =~ m{^\./plugin-sdk/(.+)$}) {
                $exports_set{$1} = 1;
            }
        }
    }
    
    return \%exports_set;
}

# Read entrypoints
sub read_entrypoints {
    my $entrypoints_path = File::Spec->catfile($repo_root, 'scripts/lib/plugin-sdk-entrypoints.json');
    open my $fh, '<:encoding(UTF-8)', $entrypoints_path or die "Cannot read $entrypoints_path: $!";
    local $/;
    my $content = <$fh>;
    close $fh;
    
    my $entrypoints = decode_json($content);
    my %entrypoints_set;
    
    for my $entry (@$entrypoints) {
        next if $entry eq 'index';
        $entrypoints_set{$entry} = 1;
    }
    
    return \%entrypoints_set;
}

# Parse plugin SDK subpath from specifier
sub parse_plugin_sdk_subpath {
    my ($specifier) = @_;
    
    if ($specifier =~ m{^openclaw/plugin-sdk/(.+)$}) {
        return $1;
    } elsif ($specifier eq 'openclaw/plugin-sdk') {
        return '';
    }
    
    return undef;
}

# Normalize repository path (simplified version)
sub normalize_repo_path {
    my ($repo_root, $file_path) = @_;
    $file_path = abs_path($file_path);
    $repo_root = abs_path($repo_root);
    
    # Remove repo root prefix
    $file_path =~ s{^\Q$repo_root\E/*}{};
    return $file_path;
}

# Collect TypeScript files from roots
sub collect_typescript_files_from_roots {
    my ($roots_ref, $options_ref) = @_;
    my @files;
    
    for my $root (@$roots_ref) {
        find(sub {
            return unless -f $_;
            return unless /\.(ts|tsx)$/i;
            # Skip test files unless includeTests is true
            return if !$options_ref->{includeTests} && /\.test\./;
            push @files, $File::Find::name;
        }, $root);
    }
    
    return sort @files;
}

# Get line number from file content and position (approximation)
sub to_line {
    my ($file_content, $position) = @_;
    my @lines = split /\n/, substr($file_content, 0, $position);
    return scalar(@lines);
}

# Visit module specifiers in source code using regex
sub visit_module_specifiers {
    my ($source_text, $callback) = @_;
    
    # Match import/export statements
    while ($source_text =~ m{(import\s+(?:[\s\S]*?from\s+)?["']([^"']+?)["']|export\s+.*?from\s+["']([^"']+?)["'])}g) {
        my $full_match = $1;
        my $specifier1 = $2 // '';
        my $specifier2 = $3 // '';
        my $specifier = $specifier1 || $specifier2;
        
        # Skip empty or non-plugin-sdk imports
        next unless $specifier =~ m{^openclaw/plugin-sdk};
        
        my $position = pos($source_text) - length($full_match);
        $callback->({
            kind => $full_match =~ /^import/ ? 'import' : 'export',
            specifier => $specifier,
            position => $position
        });
    }
}

# Compare entries for sorting
sub compare_entries {
    my ($left, $right) = @_;
    
    my $file_cmp = $left->{file} cmp $right->{file};
    return $file_cmp if $file_cmp != 0;
    
    my $line_cmp = $left->{line} <=> $right->{line};
    return $line_cmp if $line_cmp != 0;
    
    my $kind_cmp = $left->{kind} cmp $right->{kind};
    return $kind_cmp if $kind_cmp != 0;
    
    my $specifier_cmp = $left->{specifier} cmp $right->{specifier};
    return $specifier_cmp if $specifier_cmp != 0;
    
    return $left->{subpath} cmp $right->{subpath};
}

# Collect violations
sub collect_violations {
    my $entrypoints = read_entrypoints();
    my $exports = read_package_exports();
    my @files = collect_typescript_files_from_roots(\@scan_roots, { includeTests => 1 });
    
    my @violations;
    
    for my $file_path (@files) {
        open my $fh, '<:encoding(UTF-8)', $file_path or die "Cannot read $file_path: $!";
        local $/;
        my $source_text = <$fh>;
        close $fh;
        
        visit_module_specifiers($source_text, sub {
            my ($data) = @_;
            my $kind = $data->{kind};
            my $specifier = $data->{specifier};
            my $position = $data->{position};
            
            my $subpath = parse_plugin_sdk_subpath($specifier);
            return unless defined $subpath;  # Continue if not a plugin-sdk import
            
            my @missing_from;
            
            if (!exists $entrypoints->{$subpath}) {
                push @missing_from, 'scripts/lib/plugin-sdk-entrypoints.json';
            }
            
            if (!exists $exports->{$subpath}) {
                push @missing_from, 'package.json exports';
            }
            
            return if @missing_from == 0;  # No violations
            
            push @violations, {
                file => normalize_repo_path($repo_root, $file_path),
                line => to_line($source_text, $position),
                kind => $kind,
                specifier => $specifier,
                subpath => $subpath,
                missingFrom => \@missing_from
            };
        });
    }
    
    # Sort violations
    @violations = sort { compare_entries($a, $b) } @violations;
    
    return @violations;
}

# Main function
sub main {
    my @violations = collect_violations();
    
    if (@violations == 0) {
        print "OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported.\n";
        return;
    }
    
    print STDERR "Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports.\n";
    
    for my $violation (@violations) {
        my $missing_from_str = join(' and ', @{$violation->{missingFrom}});
        printf STDERR "- %s:%d [%s] %s missing from %s\n",
                      $violation->{file},
                      $violation->{line},
                      $violation->{kind},
                      $violation->{specifier},
                      $missing_from_str;
    }
    
    exit 1;
}

# Run main with error handling
eval {
    main();
};

if ($@) {
    print STDERR $@;
    exit 1;
}
