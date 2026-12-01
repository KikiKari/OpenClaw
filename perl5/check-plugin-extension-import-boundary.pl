#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "c53be37710e1a2cb5d330f7c4cc456ccbd29a409b6b60488824fabce6e5642cf", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "perl5"}
# check-plugin-extension-import-boundary.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use open qw(:std :utf8);
use File::Find;
use File::Spec;
use Cwd qw(realpath);
use JSON;
use List::Util qw(any);

# Globale Variablen
my $repo_root = realpath(File::Spec->catdir(__FILE__, '..', '..'));
my @scan_roots = ($repo_root . '/src/plugins');
my $baseline_path = $repo_root . '/test/fixtures/plugin-extension-import-boundary-inventory.json';
my $cached_inventory_promise = undef;
my $cached_expected_inventory_promise = undef;

my %bundled_web_search_providers = map { $_ => 1 } qw(brave firecrawl gemini grok kimi perplexity);
my %bundled_web_search_plugin_ids = map { $_ => 1 } qw(brave firecrawl google moonshot perplexity xai);

sub compare_entries {
    my ($left, $right) = @_;
    return ($left->{file} cmp $right->{file}) ||
           ($left->{line} <=> $right->{line}) ||
           ($left->{kind} cmp $right->{kind}) ||
           ($left->{specifier} cmp $right->{specifier}) ||
           ($left->{reason} cmp $right->{reason});
}

sub classify_resolved_extension_reason {
    my ($kind, $resolved_path) = @_;
    my $verb = $kind eq 'export' ? 're-exports' :
               $kind eq 'dynamic-import' ? 'dynamically imports' : 'imports';

    if ($resolved_path =~ m{^extensions/[^/]+/src/}) {
        return "$verb extension implementation from src/plugins";
    }
    if ($resolved_path =~ m{^extensions/[^/]+/index\.[^/]+$}) {
        return "$verb extension entrypoint from src/plugins";
    }
    return "$verb extension-owned file from src/plugins";
}

sub push_entry {
    my ($entries, $entry) = @_;
    push @$entries, $entry;
}

sub scan_import_boundary_violations {
    my ($source_file_content, $file_path) = @_;
    my @entries = ();
    my $relative_file = normalize_repo_path($repo_root, $file_path);

    # Vereinfachte Implementierung ohne TypeScript AST
    my @lines = split /\r?\n/, $source_file_content;
    for my $i (0 .. $#lines) {
        my $line_number = $i + 1;
        my $line = $lines[$i];

        # Suche nach Import-Anweisungen
        if ($line =~ /(?:import\s+|from\s+|require\(\s*)["'](.*?src\/plugins\/.*?)["']/) {
            my $specifier = $1;
            my $resolved_path = resolve_repo_specifier($repo_root, $specifier, $file_path);
            next unless defined $resolved_path && $resolved_path =~ /^src\/plugins\//;

            push_entry(\@entries, {
                file => $relative_file,
                line => $line_number,
                kind => 'import',
                specifier => $specifier,
                resolvedPath => $resolved_path,
                reason => classify_resolved_extension_reason('import', $resolved_path),
            });
        }
    }

    return \@entries;
}

sub scan_web_search_registry_smells {
    my ($source_file_content, $file_path) = @_;
    my $relative_file = normalize_repo_path($repo_root, $file_path);
    return [] unless $relative_file eq 'src/plugins/web-search-providers.ts';

    my @entries = ();
    my @lines = split /\r?\n/, $source_file_content;
    for my $i (0 .. $#lines) {
        my $line_number = $i + 1;
        my $line = $lines[$i];

        if ($line =~ /web-search-plugin-factory\.js/) {
            push_entry(\@entries, {
                file => $relative_file,
                line => $line_number,
                kind => 'registry-smell',
                specifier => '../agents/tools/web-search-plugin-factory.js',
                resolvedPath => 'src/agents/tools/web-search-plugin-factory.js',
                reason => 'imports core-owned web search provider factory into plugin registry',
            });
        }

        if ($line =~ /pluginId:\s*"([^"]+)"/ && exists $bundled_web_search_plugin_ids{$1}) {
            push_entry(\@entries, {
                file => $relative_file,
                line => $line_number,
                kind => 'registry-smell',
                specifier => $1,
                resolvedPath => $relative_file,
                reason => 'hardcodes bundled web search plugin ownership in core registry',
            });
        }

        if ($line =~ /id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"/ && exists $bundled_web_search_providers{$1}) {
            push_entry(\@entries, {
                file => $relative_file,
                line => $line_number,
                kind => 'registry-smell',
                specifier => $1,
                resolvedPath => $relative_file,
                reason => 'hardcodes bundled web search provider metadata in core registry',
            });
        }
    }

    return \@entries;
}

sub should_skip_file {
    my ($file_path) = @_;
    my $relative_file = normalize_repo_path($repo_root, $file_path);
    return 1 if $relative_file eq 'src/plugins/bundled-web-search-registry.ts';
    return 1 if $relative_file =~ m{^src/plugins/contracts/};
    return 1 if $relative_file =~ m{^src/plugins/runtime/runtime-[^/]+-contract\.[cm]?[jt]s$};
    return 0;
}

sub normalize_repo_path {
    my ($repo_root, $file_path) = @_;
    $file_path =~ s/^$repo_root\///;
    return $file_path;
}

sub resolve_repo_specifier {
    my ($repo_root, $specifier, $file_path) = @_;
    # Vereinfachte Implementierung
    return $specifier if $specifier =~ m{^src/plugins/};
    return undef;
}

sub collect_type_script_files_from_roots {
    my (@roots) = @_;
    my @files = ();

    for my $root (@roots) {
        find(sub {
            return unless /\.ts$/ && -f $_;
            push @files, $File::Find::name;
        }, $root);
    }

    return @files;
}

sub collect_type_script_inventory {
    my (%args) = @_;
    my @entries = ();

    for my $file_path (@{$args{files}}) {
        open my $fh, '<:encoding(UTF-8)', $file_path or die "Cannot open $file_path: $!";
        my $content = do { local $/; <$fh> };
        close $fh;

        my $source_file = { text => $content }; # Simuliert TypeScript SourceFile
        my @file_entries = @{$args{collectEntries}->($source_file, $file_path)};
        push @entries, @file_entries;
    }

    @entries = sort { compare_entries($a, $b) } @entries;
    return \@entries;
}

sub collect_plugin_extension_import_boundary_inventory {
    return $cached_inventory_promise if defined $cached_inventory_promise;

    my @files = collect_type_script_files_from_roots(@scan_roots);
    @files = grep { !should_skip_file($_) } @files;
    @files = sort {
        normalize_repo_path($repo_root, $a) cmp normalize_repo_path($repo_root, $b)
    } @files;

    $cached_inventory_promise = collect_type_script_inventory(
        ts => undef,
        files => \@files,
        compareEntries => \&compare_entries,
        collectEntries => sub {
            my ($source_file, $file_path) = @_;
            my @violations = @{scan_import_boundary_violations($source_file->{text}, $file_path)};
            my @smells = @{scan_web_search_registry_smells($source_file->{text}, $file_path)};
            return [@violations, @smells];
        }
    );

    return $cached_inventory_promise;
}

sub read_expected_inventory {
    return $cached_expected_inventory_promise if defined $cached_expected_inventory_promise;

    open my $fh, '<:encoding(UTF-8)', $baseline_path or die "Cannot open $baseline_path: $!";
    my $content = do { local $/; <$fh> };
    close $fh;

    $cached_expected_inventory_promise = decode_json($content);
    return $cached_expected_inventory_promise;
}

sub diff_inventory_entries {
    my ($expected, $actual, $compare_func) = @_;
    # Vereinfachte Differenzierung
    my @added = ();
    my @removed = ();

    # In Praxis würden hier komplexere Vergleiche stattfinden
    for my $item (@$actual) {
        push @added, $item unless any { compare_entries($_, $item) == 0 } @$expected;
    }

    for my $item (@$expected) {
        push @removed, $item unless any { compare_entries($_, $item) == 0 } @$actual;
    }

    return { added => \@added, removed => \@removed };
}

sub diff_inventory {
    my ($expected, $actual) = @_;
    return diff_inventory_entries($expected, $actual, \&compare_entries);
}

sub format_inventory_human {
    my ($inventory) = @_;
    return "Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found." if @$inventory == 0;

    my @lines = (
        "Rule: src/plugins/** must not import bundled plugin files",
        "Plugin extension import boundary inventory:"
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

sub format_entry {
    my ($entry) = @_;
    return "$entry->{file}:$entry->{line} [$entry->{kind}] $entry->{reason} ($entry->{specifier} -> $entry->{resolvedPath})";
}

sub run_baseline_inventory_check {
    my (%args) = @_;
    my $argv = $args{argv} // [];
    my $io = $args{io};

    # Sammle aktuelle Inventur
    my $actual = collect_plugin_extension_import_boundary_inventory();
    my $expected = read_expected_inventory();

    my $diff = diff_inventory($expected, $actual);

    if (@{$diff->{added}} || @{$diff->{removed}}) {
        print STDERR "Differences found:\n";
        for my $added (@{$diff->{added}}) {
            print STDERR "+ " . format_entry($added) . "\n";
        }
        for my $removed (@{$diff->{removed}}) {
            print STDERR "- " . format_entry($removed) . "\n";
        }
        return 1;
    } else {
        print format_inventory_human($actual) . "\n";
        return 0;
    }
}

sub run_plugin_extension_import_boundary_check {
    my ($argv, $io) = @_;
    $argv //= [];
    
    return run_baseline_inventory_check(
        argv => $argv,
        io => $io,
        collectActual => \&collect_plugin_extension_import_boundary_inventory,
        readExpected => \&read_expected_inventory,
        diffInventory => \&diff_inventory,
        formatInventoryHuman => \&format_inventory_human,
        formatEntry => \&format_entry
    );
}

sub main {
    my ($argv, $io) = @_;
    $argv //= \@ARGV;
    
    my $exit_code = run_plugin_extension_import_boundary_check($argv, $io);
    exit($exit_code) if !$io && $exit_code != 0;
    return $exit_code;
}

main() unless caller;
