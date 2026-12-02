#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "03bef937a8d668b60438d32ca9961c31aadbfdaf56b124005c4ce8f03fbed4b9", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "perl5"}
# check-web-fetch-provider-boundaries.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use File::Find;
use File::Spec;
use Cwd qw(abs_path);
use JSON;

# Helper to resolve script directory and repo root
my $script_dir = dirname(abs_path(__FILE__));
my $repo_root = dirname($script_dir);

# Configuration
my %scan_extensions = map { $_ => 1 } qw(.ts .js .mjs .cjs);
my %ignored_dir_names = map { $_ => 1 } qw(.artifacts .git .turbo build coverage dist extensions node_modules);
my %allowed_files = map { $_ => 1 } (
    'src/agents/tools/web-fetch.test-harness.ts',
    'src/config/legacy-web-fetch.ts',
    'src/config/zod-schema.agent-runtime.ts',
    'src/secrets/target-registry-data.ts'
);

my @suspicious_patterns = (
    qr/fetchFirecrawlContent/,
    qr/firecrawl-fetch-provider\.js/,
    qr/createFirecrawlWebFetchProvider/,
    qr/providerId:\s*"firecrawl"/,
    qr/provider:\s*"firecrawl"/,
    qr/id:\s*"firecrawl"/,
);

sub dirname {
    my ($path) = @_;
    $path =~ s/[\/\\][^\/\\]*$//;
    return $path;
}

sub collect_source_file_contents {
    my ($repo_root, $scan_roots, $scan_extensions_ref, $ignored_dir_names_ref) = @_;
    my @files;
    my %seen;

    for my $root (@$scan_roots) {
        my $full_root = File::Spec->catdir($repo_root, $root);
        find(sub {
            return if -d $_ && exists $ignored_dir_names_ref->{$_};
            my $file = $File::Find::name;
            return unless -f $file;
            my ($suffix) = $file =~ /(\.[^.]+)$/;
            return unless exists $scan_extensions_ref->{$suffix};

            # Compute relative path
            my $rel_path = File::Spec->abs2rel($file, $repo_root);
            $rel_path =~ s|\\|/|g;  # Normalize separators

            return if $seen{$rel_path}++;
            
            open my $fh, '<:encoding(UTF-8)', $file or die "Cannot open $file: $!";
            my $content = do { local $/; <$fh> };
            close $fh;

            push @files, {
                relativeFile => $rel_path,
                content      => $content
            };
        }, $full_root);
    }

    return @files;
}

sub collect_web_fetch_provider_boundary_violations {
    my @violations;
    my @files = collect_source_file_contents(
        $repo_root,
        ['src'],
        \%scan_extensions,
        \%ignored_dir_names
    );

    for my $file_data (@files) {
        my $relative_file = $file_data->{relativeFile};
        my $content       = $file_data->{content};

        next if exists $allowed_files{$relative_file};
        next if $relative_file =~ /\.test\./;

        my @lines = split /\r?\n/, $content;
        for my $i (0 .. $#lines) {
            my $line = $lines[$i];
            next unless $line =~ /firecrawl/i;

            for my $pattern (@suspicious_patterns) {
                if ($line =~ /$pattern/) {
                    push @violations, {
                        file   => $relative_file,
                        line   => $i + 1,
                        reason => 'core web-fetch runtime/tooling contains Firecrawl-specific fetch logic'
                    };
                    last;
                }
            }
        }
    }

    # Sort by file then line number
    @violations = sort {
        $a->{file} cmp $b->{file} ||
        $a->{line} <=> $b->{line}
    } @violations;

    return @violations;
}

sub main {
    my ($argv_ref, $io_ref) = @_;
    my $json = grep { $_ eq '--json' } @$argv_ref;
    my @violations = collect_web_fetch_provider_boundary_violations();

    my $write_stdout = sub {
        my ($chunk) = @_;
        if ($io_ref && $io_ref->{stdout} && $io_ref->{stdout}->{write}) {
            $io_ref->{stdout}->write($chunk);
        } else {
            print STDOUT $chunk;
        }
    };

    my $write_stderr = sub {
        my ($chunk) = @_;
        if ($io_ref && $io_ref->{stderr} && $io_ref->{stderr}->{write}) {
            $io_ref->{stderr}->write($chunk);
        } else {
            print STDERR $chunk;
        }
    };

    if ($json) {
        $write_stdout->(to_json(\@violations, { pretty => 1 }) . "\n");
    } elsif (@violations) {
        for my $violation (@violations) {
            $write_stderr->("$violation->{file}:$violation->{line} $violation->{reason}\n");
        }
    }

    return @violations ? 1 : 0;
}

# Simulate runAsScript behavior
if (!caller) {
    my @args = @ARGV;
    my $exit_code = main(\@args, undef);
    exit($exit_code) if $exit_code != 0;
}

1;
