#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "46ba97a882b45bed1ec98489003b6ea2cb7331e4774d8b5da83e45428fa03f62", "source_sha256": "4252ea2457fcacdde20bb203479a1fcfbb9fa70ecf111838b7f2ac7c0902a093", "target_language": "perl5"}
# test-hotspots.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/test-hotspots.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Getopt::Long;
use File::Spec;
use Cwd 'abs_path';
use JSON;
use Time::HiRes qw(time);

# Hilfsfunktion zur Formatierung von Millisekunden
sub format_ms {
    my ($ms) = @_;
    if ($ms >= 1000) {
        return sprintf("%.2fs", $ms / 1000);
    } else {
        return sprintf("%dms", $ms);
    }
}

# Lade Vitest-Bericht aus Argumenten
sub load_vitest_report_from_args {
    my ($opts, $cache_name) = @_;
    my $report_path = $opts->{report};
    if (!$report_path) {
        die "Bitte geben Sie entweder --config oder --report an.\n";
    }
    open my $fh, '<', $report_path or die "Kann Bericht nicht lesen: $!\n";
    local $/;
    my $content = <$fh>;
    close $fh;
    return decode_json($content);
}

# Parse Vitest-Bericht-Argumente
sub parse_vitest_report_args {
    my ($argv_ref, $defaults) = @_;
    my %opts = %$defaults;
    my @argv = @$argv_ref;

    GetOptions(
        'config=s' => \$opts{config},
        'report=s' => \$opts{report},
        'limit=i'  => \$opts{limit},
        'help'     => \$opts{help},
    ) or die "Falsche Optionen\n";

    return \%opts;
}

# Sammle Vitest-Dateidauern
sub collect_vitest_file_durations {
    my ($report) = @_;
    my @file_results;

    for my $file (@{$report->{files}}) {
        my $total_duration = 0;
        my $test_count = 0;

        # Durchlaufe alle Tests in der Datei
        for my $suite (@{$file->{suites}}) {
            $total_duration += $suite->{duration} // 0;
            $test_count += scalar @{$suite->{tests}};
        }

        push @file_results, {
            file       => $file->{filepath},
            durationMs => $total_duration * 1000,  # Konvertiere Sekunden zu ms
            testCount  => $test_count,
        };
    }

    return \@file_results;
}

# Hauptlogik
my $defaults = {
    config => "test/vitest/vitest.unit.config.ts",
    limit  => 20,
};

my $opts = parse_vitest_report_args(\@ARGV, $defaults);

if ($opts->{help}) {
    print <<'HELP_TEXT';
Usage: perl test-hotspots.pl [options]

Print the slowest test files from a Vitest JSON report.

Options:
  --config <path>    Vitest config to run when no report is supplied
  --report <path>    Reuse an existing Vitest JSON report
  --limit <count>    Number of files to print (default: 20)
  --help             Show this help text

Examples:
  perl test-hotspots.pl
  perl test-hotspots.pl --config test/vitest/vitest.channels.config.ts --limit 10
  perl test-hotspots.pl --report /tmp/vitest-report.json
HELP_TEXT
    exit 0;
}

my $report = load_vitest_report_from_args($opts, "openclaw-vitest-hotspots");

my $file_results = collect_vitest_file_durations($report);

# Sortiere nach Dauer absteigend
@$file_results = sort { $b->{durationMs} <=> $a->{durationMs} } @$file_results;

my @top = @{$file_results}[0 .. ($opts->{limit} - 1)];
my $total_duration_ms = 0;
$total_duration_ms += $_->{durationMs} for @$file_results;

print "\n[test-hotspots] top " . scalar(@top) . " by file duration (" . format_ms($total_duration_ms) . " total)\n";

for my $i (0 .. $#top) {
    my $item = $top[$i];
    my $label = sprintf("%2d", $i + 1);
    my $duration = sprintf("%10s", format_ms($item->{durationMs}));
    my $tests = sprintf("%4d", $item->{testCount});
    print "$label. $duration | tests=$tests | $item->{file}\n";
}
