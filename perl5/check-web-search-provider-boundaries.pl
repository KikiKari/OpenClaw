#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "9ce0bd0773609e8a8c2dc18b277ab0097b9fd00130aabd004661a35f8ccc898b", "source_sha256": "c47ace2bc6f762788a05d3adebd1d6a0eab97a57ad4d2b2994bb12d1c4c07dd0", "target_language": "perl5"}
# check-web-search-provider-boundaries.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-search-provider-boundaries.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use open qw(:std :utf8);
use File::Find;
use File::Spec;
use Cwd qw(abs_path);
use JSON::PP;
use Getopt::Long;

my $script_dir = dirname(__FILE__);
my $repo_root = abs_path(File::Spec->catdir($script_dir, '..'));
my $baseline_path = File::Spec->catfile($repo_root, 'test', 'fixtures', 'web-search-provider-boundary-inventory.json');

my @scan_roots = ('src');
my %scan_extensions = map { $_ => 1 } qw(.ts .js .mjs .cjs);
my %ignored_dir_names = map { $_ => 1 } qw(.artifacts .git .turbo build coverage dist extensions node_modules);

my %bundled_provider_plugin_to_search_provider = (
    'brave' => 'brave',
    'firecrawl' => 'firecrawl',
    'google' => 'gemini',
    'moonshot' => 'kimi',
    'perplexity' => 'perplexity',
    'xai' => 'grok',
);

my %provider_ids = map { $_ => 1 } qw(brave firecrawl gemini grok kimi perplexity shared);

my %allowed_generic_files = map { $_ => 1 } (
    'src/agents/tools/web-search.ts',
    'src/commands/onboard-search.ts',
    'src/plugins/bundled-web-search-registry.ts',
    'src/secrets/runtime-web-tools.ts',
    'src/web-search/runtime.ts',
);

my %ignored_files = map { $_ => 1 } (
    'src/config/config.web-search-provider.test.ts',
    'src/plugins/contracts/loader.contract.test.ts',
    'src/plugins/contracts/registry.contract.test.ts',
    'src/plugins/web-search-providers.test.ts',
    'src/secrets/runtime-web-tools.test.ts',
);

my $web_search_provider_inventory_promise;

sub dirname {
    my ($path) = @_;
    $path =~ s/\/[^\/]*$//;
    return $path;
}

sub compare_inventory_entries {
    my ($left, $right) = @_;
    my $cmp = $left->{provider} cmp $right->{provider};
    return $cmp if $cmp != 0;
    $cmp = $left->{file} cmp $right->{file};
    return $cmp if $cmp != 0;
    $cmp = $left->{line} <=> $right->{line};
    return $cmp if $cmp != 0;
    return $left->{reason} cmp $right->{reason};
}

sub push_entry {
    my ($inventory, $entry) = @_;
    if (!exists $provider_ids{$entry->{provider}}) {
        die "Unknown provider id in boundary inventory: $entry->{provider}";
    }
    push @$inventory, $entry;
}

sub scan_web_search_provider_registry {
    my ($lines, $relative_file, $inventory) = @_;
    
    for my $i (0 .. $#{$lines}) {
        my $line_number = $i + 1;
        my $line = $lines->[$i];
        
        if ($line =~ /firecrawl-search-provider\.js/) {
            push_entry($inventory, {
                provider => 'shared',
                file => $relative_file,
                line => $line_number,
                reason => 'imports extension web search provider implementation into core registry'
            });
        }
        
        if ($line =~ /web-search-plugin-factory\.js/) {
            push_entry($inventory, {
                provider => 'shared',
                file => $relative_file,
                line => $line_number,
                reason => 'imports shared web search provider registration helper into core registry'
            });
        }
        
        if ($line =~ /pluginId:\s*"([^"]+)"/) {
            my $plugin_id = $1;
            my $provider_from_plugin = $bundled_provider_plugin_to_search_provider{$plugin_id};
            if ($provider_from_plugin) {
                push_entry($inventory, {
                    provider => $provider_from_plugin,
                    file => $relative_file,
                    line => $line_number,
                    reason => 'hardcodes bundled web search plugin ownership in core registry'
                });
            }
        }
        
        if ($line =~ /id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"/) {
            my $provider_match = $1;
            push_entry($inventory, {
                provider => $provider_match,
                file => $relative_file,
                line => $line_number,
                reason => 'hardcodes bundled web search provider id in core registry'
            });
        }
    }
}

sub scan_generic_core_imports {
    my ($lines, $relative_file, $inventory) = @_;
    
    return if exists $allowed_generic_files{$relative_file};
    
    for my $i (0 .. $#{$lines}) {
        my $line_number = $i + 1;
        my $line = $lines->[$i];
        
        if ($line =~ /web-search-providers\.js/) {
            push_entry($inventory, {
                provider => 'shared',
                file => $relative_file,
                line => $line_number,
                reason => 'imports bundled web search registry outside allowed generic plumbing'
            });
        }
        
        if ($line =~ /web-search-plugin-factory\.js/) {
            push_entry($inventory, {
                provider => 'shared',
                file => $relative_file,
                line => $line_number,
                reason => 'imports web search provider registration helper outside extensions'
            });
        }
    }
}

sub collect_source_file_contents {
    my ($args) = @_;
    my $repo_root = $args->{repoRoot};
    my $scan_roots = $args->{scanRoots};
    my $scan_extensions = $args->{scanExtensions};
    my $ignored_dir_names = $args->{ignoredDirNames};
    
    my @files;
    
    for my $root (@$scan_roots) {
        my $full_root = File::Spec->catdir($repo_root, $root);
        find(sub {
            return if -d $_;
            
            # Check if any parent directory is ignored
            my $current_dir = $File::Find::dir;
            while ($current_dir ne $full_root) {
                my ($volume, $directories, $filename) = File::Spec->splitpath($current_dir);
                if (exists $ignored_dir_names->{$filename}) {
                    return;
                }
                last if $current_dir eq File::Spec->rootdir();
                $current_dir = dirname($current_dir);
            }
            
            # Check file extension
            my ($volume, $directories, $filename) = File::Spec->splitpath($_);
            my ($name, $path, $suffix) = File::Spec->splitpath($_, 1);
            return unless exists $scan_extensions->{$suffix};
            
            my $full_path = $File::Find::name;
            my $relative_file = File::Spec->abs2rel($full_path, $repo_root);
            
            open my $fh, '<:encoding(UTF-8)', $_ or die "Cannot open $_: $!";
            my $content = do { local $/; <$fh> };
            close $fh;
            
            push @files, {
                relativeFile => $relative_file,
                content => $content
            };
        }, $full_root);
    }
    
    return \@files;
}

sub collect_web_search_provider_boundary_inventory {
    unless ($web_search_provider_inventory_promise) {
        $web_search_provider_inventory_promise = sub {
            my @inventory;
            my $files = collect_source_file_contents({
                repoRoot => $repo_root,
                scanRoots => \@scan_roots,
                scanExtensions => \%scan_extensions,
                ignoredDirNames => \%ignored_dir_names
            });
            
            for my $file_info (@$files) {
                my $relative_file = $file_info->{relativeFile};
                my $content = $file_info->{content};
                
                next if exists $ignored_files{$relative_file} || $relative_file =~ /\.test\./;
                
                my @lines = split /\r?\n/, $content;
                
                if ($relative_file eq 'src/plugins/web-search-providers.ts') {
                    scan_web_search_provider_registry(\@lines, $relative_file, \@inventory);
                    next;
                }
                
                scan_generic_core_imports(\@lines, $relative_file, \@inventory);
            }
            
            @inventory = sort { compare_inventory_entries($a, $b) } @inventory;
            return \@inventory;
        };
    }
    
    return $web_search_provider_inventory_promise->();
}

sub read_expected_inventory {
    if (-f $baseline_path) {
        open my $fh, '<:encoding(UTF-8)', $baseline_path or die "Cannot open $baseline_path: $!";
        my $json_text = do { local $/; <$fh> };
        close $fh;
        return decode_json($json_text);
    } else {
        return [];
    }
}

sub diff_inventory_entries {
    my ($expected, $actual, $compare_func) = @_;
    
    my @added;
    my @removed;
    
    my %expected_map;
    for my $item (@$expected) {
        my $key = "$item->{provider}|$item->{file}|$item->{line}|$item->{reason}";
        $expected_map{$key} = $item;
    }
    
    my %actual_map;
    for my $item (@$actual) {
        my $key = "$item->{provider}|$item->{file}|$item->{line}|$item->{reason}";
        $actual_map{$key} = $item;
    }
    
    for my $key (keys %actual_map) {
        push @added, $actual_map{$key} unless exists $expected_map{$key};
    }
    
    for my $key (keys %expected_map) {
        push @removed, $expected_map{$key} unless exists $actual_map{$key};
    }
    
    @added = sort { $compare_func->($a, $b) } @added;
    @removed = sort { $compare_func->($a, $b) } @removed;
    
    return {
        added => \@added,
        removed => \@removed
    };
}

sub diff_inventory {
    my ($expected, $actual) = @_;
    return diff_inventory_entries($expected, $actual, \&compare_inventory_entries);
}

sub format_inventory_human {
    my ($inventory) = @_;
    
    if (@$inventory == 0) {
        return "No web search provider boundary inventory entries found.";
    }
    
    my @lines = ("Web search provider boundary inventory:");
    my $active_provider = "";
    
    for my $entry (@$inventory) {
        if ($entry->{provider} ne $active_provider) {
            $active_provider = $entry->{provider};
            push @lines, "$active_provider:";
        }
        push @lines, "  - $entry->{file}:$entry->{line} $entry->{reason}";
    }
    
    return join("\n", @lines);
}

sub format_entry {
    my ($entry) = @_;
    return "$entry->{provider} $entry->{file}:$entry->{line} $entry->{reason}";
}

sub run_baseline_inventory_check {
    my ($args) = @_;
    my $argv = $args->{argv} // [];
    my $io = $args->{io};
    my $collect_actual = $args->{collectActual};
    my $read_expected = $args->{readExpected};
    my $diff_inventory = $args->{diffInventory};
    my $format_inventory_human = $args->{formatInventoryHuman};
    my $format_entry = $args->{formatEntry};
    
    my $update_baseline = 0;
    GetOptions('update-baseline' => \$update_baseline);
    
    my $expected = $read_expected->();
    my $actual = $collect_actual->();
    
    if ($update_baseline) {
        if ($io) {
            print {$io->{stdout}} "Updating baseline...\n";
        } else {
            print "Updating baseline...\n";
        }
        
        open my $fh, '>:encoding(UTF-8)', $baseline_path or die "Cannot write to $baseline_path: $!";
        print $fh encode_json($actual);
        close $fh;
        
        return 0;
    }
    
    my $diff = $diff_inventory->($expected, $actual);
    my @added = @{$diff->{added}};
    my @removed = @{$diff->{removed}};
    
    if (@added == 0 && @removed == 0) {
        if ($io) {
            print {$io->{stdout}} "Web search provider boundary check passed.\n";
        } else {
            print "Web search provider boundary check passed.\n";
        }
        return 0;
    }
    
    if (@added > 0) {
        if ($io) {
            print {$io->{stderr}} "New web search provider boundary entries detected:\n";
            for my $entry (@added) {
                print {$io->{stderr}} "+ " . $format_entry->($entry) . "\n";
            }
        } else {
            print STDERR "New web search provider boundary entries detected:\n";
            for my $entry (@added) {
                print STDERR "+ " . $format_entry->($entry) . "\n";
            }
        }
    }
    
    if (@removed > 0) {
        if ($io) {
            print {$io->{stderr}} "Removed web search provider boundary entries detected:\n";
            for my $entry (@removed) {
                print {$io->{stderr}} "- " . $format_entry->($entry) . "\n";
            }
        } else {
            print STDERR "Removed web search provider boundary entries detected:\n";
            for my $entry (@removed) {
                print STDERR "- " . $format_entry->($entry) . "\n";
            }
        }
    }
    
    if ($io) {
        print {$io->{stderr}} "\n";
        print {$io->{stderr}} "If these changes are intentional, update the baseline with:\n";
        print {$io->{stderr}} "  perl " . __FILE__ . " --update-baseline\n";
    } else {
        print STDERR "\n";
        print STDERR "If these changes are intentional, update the baseline with:\n";
        print STDERR "  perl " . __FILE__ . " --update-baseline\n";
    }
    
    return 1;
}

sub run_web_search_provider_boundary_check {
    my ($argv, $io) = @_;
    $argv //= [@ARGV];
    
    return run_baseline_inventory_check({
        argv => $argv,
        io => $io,
        collectActual => \&collect_web_search_provider_boundary_inventory,
        readExpected => \&read_expected_inventory,
        diffInventory => \&diff_inventory,
        formatInventoryHuman => \&format_inventory_human,
        formatEntry => \&format_entry
    });
}

sub main {
    my ($argv, $io) = @_;
    $argv //= [@ARGV];
    
    my $exit_code = run_web_search_provider_boundary_check($argv, $io);
    unless ($io || $exit_code == 0) {
        exit $exit_code;
    }
    return $exit_code;
}

main() unless caller;
