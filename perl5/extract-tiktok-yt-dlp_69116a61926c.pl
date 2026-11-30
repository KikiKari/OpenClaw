#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "535e9533922ab4b95ddbe8dddaa5b90f10688ec3b61dd5a9b539ab0a37085065", "source_sha256": "b00f64d55d344bbcc351ae7ade12137f0d9293b556aa0881ede43bef5bcb778b", "target_language": "perl5"}
# extract-tiktok-yt-dlp.sh — portiert nach perl5
# Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-yt-dlp.sh
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON;
use File::Temp qw(tempdir);
use POSIX qw(strftime);

# Bounded fallback used by the enhanced extractor. Temporary files are cleaned
# on every exit and output is normalized again by tiktok-get-stream.js.
# Standalone overload exits 75 before yt-dlp starts.

my $username = $ARGV[0] // '';
$username =~ s/^@//;

my $format = $ARGV[1] // 'best';
my $json_flag = $ARGV[2] // '';

my $timestamp = strftime('%Y-%m-%dT%H:%M:%SZ', gmtime());
my $tmp_dir = tempdir('/tmp/tiktok-yt-dlp.XXXXXX', CLEANUP => 1);

sub emit_json {
    my %payload;
    my @keys = qw(success method username url format error timestamp status);
    for my $i (0 .. $#keys) {
        last if $i > $#_;
        my $value = $_[$i];
        next if !defined $value || $value eq '';
        $payload{$keys[$i]} = $value;
    }
    if (exists $payload{success}) {
        $payload{success} = lc($payload{success}) eq 'true';
    }
    print encode_json(\%payload) . "\n";
}

if ($username !~ /^[A-Za-z0-9._]{1,24}$/) {
    print STDERR "Invalid TikTok username\n";
    exit 64;
}

my %valid_formats = map { $_ => 1 } (
    'hls-origin/hls-pull/hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-origin/flv-hd/flv-ld',
    'hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld',
    'hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld',
    'hls-hd/hls-sd/hls-ld/flv-hd/flv-sd/flv-ld',
    'hls-sd/hls-ld/flv-sd/flv-ld',
    'hls-ld/flv-ld',
    'hls-origin/hls-hd/hls-sd/hls-ld/hls-pull/flv-origin/flv-hd/flv-ld'
);

unless (exists $valid_formats{$format}) {
    print STDERR "Invalid yt-dlp format\n";
    exit 64;
}

my $load_per_cpu = qx(uname -s | grep -q Linux && cat /proc/loadavg | awk '{print \$1}' || sysctl -n vm.loadavg | tr -d '{}' | awk '{print \$1}') // 0;
chomp $load_per_cpu;
my $cpu_count = qx(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 1);
chomp $cpu_count;
$cpu_count = 1 if !$cpu_count || $cpu_count <= 0;
my $normalized_load = $load_per_cpu / $cpu_count;
my $max_load = $ENV{'TIKTOK_MAX_LOAD_PER_CPU'} // 1.5;

if ($normalized_load > $max_load) {
    emit_json('false', 'yt-dlp', $username, '', $format, 'host overloaded', $timestamp, 'overloaded');
    exit 75;
}

my $yt_dlp_path = `which yt-dlp`;
chomp $yt_dlp_path;
if (!$yt_dlp_path || !-x $yt_dlp_path) {
    emit_json('false', 'yt-dlp', $username, '', $format, 'yt-dlp not installed', $timestamp, 'dependency_missing');
    exit 2;
}

my $live_url = "https://www.tiktok.com/\@$username/live";
my $stdout_file = "$tmp_dir/stdout.json";
my $stderr_file = "$tmp_dir/stderr.log";

my $exit_code = system("yt-dlp --no-warnings --dump-single-json --skip-download --format '$format' '$live_url' >'$stdout_file' 2>'$stderr_file'");
$exit_code >>= 8;

if ($exit_code != 0) {
    my $status = 'technical_error';
    my $code = 2;
    if (-f $stderr_file) {
        open my $fh, '<', $stderr_file or die "Cannot read stderr file: $!";
        my $content = do { local $/; <$fh> };
        close $fh;
        if ($content =~ /not currently live|No live cdn found|not available|private video/i) {
            $status = 'offline';
            $code = 1;
        }
        $content = substr($content, 0, 1000) if length($content) > 1000;
        emit_json('false', 'yt-dlp', $username, '', $format, $content, $timestamp, $status);
    } else {
        emit_json('false', 'yt-dlp', $username, '', $format, 'unknown error', $timestamp, $status);
    }
    exit $code;
}

my $url = '';
if (-f $stdout_file) {
    open my $fh, '<', $stdout_file or die "Cannot read stdout file: $!";
    my $json_text = do { local $/; <$fh> };
    close $fh;
    
    eval {
        my $data = decode_json($json_text);
        my @candidates;
        
        if (exists $data->{url} && defined $data->{url}) {
            push @candidates, $data->{url};
        }
        
        if (exists $data->{formats} && ref $data->{formats} eq 'ARRAY') {
            for my $item (@{$data->{formats}}) {
                if (ref $item eq 'HASH' && exists $item->{url} && defined $item->{url}) {
                    push @candidates, $item->{url};
                }
            }
        }
        
        for my $value (@candidates) {
            my $low = lc($value);
            if ($value =~ /^https:\/\// && ($low =~ /\.m3u8/ || $low =~ /\.flv/) && $low !~ /only_audio=1/) {
                $url = $value;
                last;
            }
        }
    };
}

if (!$url) {
    emit_json('false', 'yt-dlp', $username, '', $format, 'could not extract HTTPS video URL', $timestamp, 'offline');
    exit 1;
}

if ($json_flag eq '--json') {
    emit_json('true', 'yt-dlp', $username, $url, $format, '', $timestamp, 'live');
} else {
    print "$url\n";
}
