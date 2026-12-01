#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "f319596ffdd9b2a41067cbfc515abc58daa8f4d477ec2bba165b3831332da940", "source_sha256": "c6c7301dda8709e6c39c53f79a83f8f7938854384f4e21e1114095d876e51a6d", "target_language": "perl5"}
# test-cli-startup-bench-budget.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/test-cli-startup-bench-budget.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use open qw(:std :utf8);
use Getopt::Long qw(GetOptionsFromArray);
use File::Path qw(make_path);
use File::Spec;
use Cwd qw(getcwd);
use JSON::PP qw(decode_json);
use IPC::Run3 qw(run3);

my $CLI_STARTUP_BENCH_FIXTURE_PATH = "test/fixtures/cli-startup-bench.json";

sub format_ms {
    my ($value) = @_;
    return sprintf("%.1fms", $value);
}

sub format_mb {
    my ($value) = @_;
    return sprintf("%.1fMB", $value);
}

# Help handling
my @args_without_script = @ARGV;
my $show_help = grep { $_ eq '--help' } @args_without_script;

if ($show_help) {
    print join("\n",
        "Usage: perl test-cli-startup-bench-budget.pl [options]",
        "",
        "Compare current CLI benchmark results against the checked-in fixture.",
        "",
        "Options:",
        "  --baseline <path>             Baseline fixture path",
        "  --report <path>               Reuse an existing current benchmark report",
        "  --entry <path>                CLI entry to benchmark when report is omitted",
        "  --preset <name>               startup | real | all (default: all)",
        "  --runs <n>                    Measured runs per case (default: 1)",
        "  --warmup <n>                  Warmup runs per case (default: 0)",
        "  --timeout-ms <ms>             Per-run timeout (default: 30000)",
        "  --max-duration-regression-pct <n>",
        "                                Fail if avg duration regresses more than this percent",
        "  --max-rss-regression-pct <n>  Fail if avg RSS regresses more than this percent",
        "  --help                        Show this help text",
        "",
        "Example:",
        "  perl test-cli-startup-bench-budget.pl --preset real --max-duration-regression-pct 15",
    ) . "\n";
    exit(0);
}

# Default values and environment variables
my $OPENCLAW_STARTUP_BENCH_MAX_DURATION_REGRESSION_PCT = $ENV{OPENCLAW_STARTUP_BENCH_MAX_DURATION_REGRESSION_PCT};
my $OPENCLAW_STARTUP_BENCH_MAX_RSS_REGRESSION_PCT = $ENV{OPENCLAW_STARTUP_BENCH_MAX_RSS_REGRESSION_PCT};

my %opts = (
    baseline => $CLI_STARTUP_BENCH_FIXTURE_PATH,
    report => "",
    entry => "openclaw.mjs",
    preset => "all",
    runs => 1,
    warmup => 0,
    timeout_ms => 30000,
    max_duration_regression_pct => defined $OPENCLAW_STARTUP_BENCH_MAX_DURATION_REGRESSION_PCT ?
                                   $OPENCLAW_STARTUP_BENCH_MAX_DURATION_REGRESSION_PCT : 20,
    max_rss_regression_pct => defined $OPENCLAW_STARTUP_BENCH_MAX_RSS_REGRESSION_PCT ?
                              $OPENCLAW_STARTUP_BENCH_MAX_RSS_REGRESSION_PCT : 20,
);

GetOptionsFromArray(\@args_without_script,
    "baseline=s" => \$opts{baseline},
    "report=s" => \$opts{report},
    "entry=s" => \$opts{entry},
    "preset=s" => \$opts{preset},
    "runs=i" => \$opts{runs},
    "warmup=i" => \$opts{warmup},
    "timeout-ms=i" => \$opts{timeout_ms},
    "max-duration-regression-pct=f" => \$opts{max_duration_regression_pct},
    "max-rss-regression-pct=f" => \$opts{max_rss_regression_pct},
) or die "Error in command line arguments\n";

# Validation for integer options
die "runs must be >= 1\n" unless $opts{runs} >= 1;
die "warmup must be >= 0\n" unless $opts{warmup} >= 0;
die "timeout-ms must be >= 1\n" unless $opts{timeout_ms} >= 1;
die "max-duration-regression-pct must be >= 0\n" unless $opts{max_duration_regression_pct} >= 0;
die "max-rss-regression-pct must be >= 0\n" unless $opts{max_rss_regression_pct} >= 0;

sub resolve_current_report_path {
    if ($opts{report}) {
        return $opts{report};
    }
    
    my $report_path = ".artifacts/cli-startup-bench.current.json";
    
    # Create directory if it doesn't exist
    my ($volume, $directories) = File::Spec->splitpath($report_path);
    my $dir_path = File::Spec->catpath($volume, $directories, "");
    make_path($dir_path) or die "Failed to create directory $dir_path: $!";
    
    my @args = (
        "node",
        "--import",
        "tsx",
        "scripts/bench-cli-startup.ts",
        "--entry",
        $opts{entry},
        "--preset",
        $opts{preset},
        "--runs",
        $opts{runs},
        "--warmup",
        $opts{warmup},
        "--timeout-ms",
        $opts{timeout_ms},
        "--output",
        $report_path
    );
    
    my $result = system(@args);
    if ($result != 0) {
        exit($result >> 8);
    }
    
    return $report_path;
}

sub read_json_file {
    my ($file_path) = @_;
    open my $fh, '<:encoding(UTF-8)', $file_path or die "Could not open file '$file_path': $!";
    local $/;
    my $content = <$fh>;
    close $fh;
    return decode_json($content);
}

sub index_cases {
    my ($report) = @_;
    my %cases_map;
    
    my $cases = $report->{primary}->{cases} // [];
    for my $entry (@$cases) {
        $cases_map{$entry->{id}} = $entry;
    }
    
    return %cases_map;
}

# Read reports
my $baseline = read_json_file($opts{baseline});
my $current_path = resolve_current_report_path();
my $current = read_json_file($current_path);

my %baseline_cases = index_cases($baseline);
my %current_cases = index_cases($current);

my $failed = 0;

for my $id (keys %baseline_cases) {
    my $baseline_case = $baseline_cases{$id};
    my $current_case = $current_cases{$id};
    
    if (!$current_case) {
        print STDERR "[test-cli-startup-bench-budget] missing current case $id\n";
        $failed = 1;
        next;
    }
    
    my $baseline_duration = $baseline_case->{summary}->{durationMs}->{avg};
    my $current_duration = $current_case->{summary}->{durationMs}->{avg};
    
    if (defined $baseline_duration && defined $current_duration &&
        $baseline_duration > 0) {
        my $allowed_duration = $baseline_duration * (1 + $opts{max_duration_regression_pct} / 100);
        if ($current_duration > $allowed_duration) {
            print STDERR "[test-cli-startup-bench-budget] $baseline_case->{name} avg duration " .
                         format_ms($current_duration) . " exceeded " . 
                         format_ms($allowed_duration) . " (baseline " . 
                         format_ms($baseline_duration) . ", +" . 
                         $opts{max_duration_regression_pct} . "%).\n";
            $failed = 1;
        }
    }
    
    my $baseline_rss = $baseline_case->{summary}->{maxRssMb}->{avg};
    my $current_rss = $current_case->{summary}->{maxRssMb}->{avg};
    
    if (defined $baseline_rss && defined $current_rss && $baseline_rss > 0) {
        my $allowed_rss = $baseline_rss * (1 + $opts{max_rss_regression_pct} / 100);
        if ($current_rss > $allowed_rss) {
            print STDERR "[test-cli-startup-bench-budget] $baseline_case->{name} avg RSS " .
                         format_mb($current_rss) . " exceeded " . 
                         format_mb($allowed_rss) . " (baseline " . 
                         format_mb($baseline_rss) . ", +" . 
                         $opts{max_rss_regression_pct} . "%).\n";
            $failed = 1;
        }
    }
    
    my $duration_str = defined $current_duration ? format_ms($current_duration) : "n/a";
    my $baseline_duration_str = defined $baseline_duration ? format_ms($baseline_duration) : "n/a";
    my $rss_str = defined $current_rss ? format_mb($current_rss) : "n/a";
    my $baseline_rss_str = defined $baseline_rss ? format_mb($baseline_rss) : "n/a";
    
    print "[test-cli-startup-bench-budget] $baseline_case->{name} duration=$duration_str baseline=$baseline_duration_str rss=$rss_str baselineRss=$baseline_rss_str\n";
}

if ($failed) {
    exit(1);
}
