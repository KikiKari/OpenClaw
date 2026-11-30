#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "108ab53c806a09b6810d3b0be64443b35647f2f61ac62f078b958a88e0aef3ad", "source_sha256": "fecaa7522aec9008996f5664c745893f7fb7a2a4a3134a9f2855acde7f79596c", "target_language": "perl5"}
# extract-tiktok-streamlink.sh — portiert nach perl5
# Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-streamlink.sh
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON;
use POSIX qw(strftime);

my $username = $ARGV[0] // '';
$username =~ s/^@//;
my $quality = $ARGV[1] // 'best';
my $json_flag = $ARGV[2] // '';
my $timestamp = strftime("%Y-%m-%dT%H:%M:%SZ", gmtime);

sub emit_json {
    my (@values) = @_;
    my @keys = qw(success method username url quality author title error timestamp status);
    my %payload;
    for my $i (0 .. $#keys) {
        if ($i <= $#values && defined $values[$i] && $values[$i] ne '') {
            $payload{$keys[$i]} = $values[$i];
        }
    }
    if (exists $payload{success}) {
        $payload{success} = lc($payload{success}) eq 'true' ? JSON::true : JSON::false;
    }
    print encode_json(\%payload) . "\n";
}

if ($username !~ /^[A-Za-z0-9._]{1,24}$/) {
    print STDERR "Invalid TikTok username\n";
    exit 64;
}

my %valid_qualities = map { $_ => 1 } qw(best worst original 1080p60 720p60 720p 540p 360p auto);
if (!exists $valid_qualities{$quality}) {
    print STDERR "Invalid stream quality\n";
    exit 64;
}

my $load_per_cpu = qx(uname -s 2>/dev/null | grep -q Linux && cat /proc/loadavg | awk '{print int(\$1*100)/100 "/" qx(nproc 2>/dev/null || echo 1)}' | awk '{split(\$0,a,"/"); print a[1]/(a[2]>0?a[2]:1)}');
chomp($load_per_cpu) if defined $load_per_cpu;
$load_per_cpu = 0 unless defined $load_per_cpu && $load_per_cpu =~ /^\d+(\.\d+)?$/;

my $max_load = $ENV{TIKTOK_MAX_LOAD_PER_CPU} // 1.5;
if ($load_per_cpu > $max_load) {
    emit_json("false", "streamlink", $username, "", $quality, "", "", "host overloaded", $timestamp, "overloaded");
    exit 75;
}

my $has_streamlink = system('which streamlink > /dev/null 2>&1') == 0;
if (!$has_streamlink) {
    emit_json("false", "streamlink", $username, "", $quality, "", "", "streamlink not installed", $timestamp, "dependency_missing");
    exit 2;
}

my $live_url = "https://www.tiktok.com/\@$username/live";
my %selector_map = (
    'original' => 'origin,uhd_60,hd_60,hd,sd,ld,best,worst',
    'auto'     => 'best,origin,uhd_60,hd_60,hd,sd,ld,worst',
    '1080p60'  => 'uhd_60,hd_60,hd,sd,ld,worst',
    '720p60'   => 'hd_60,hd,sd,ld,worst',
    '720p'     => 'hd,sd,ld,worst',
    '540p'     => 'sd,ld,worst',
    '360p'     => 'ld,worst'
);
my $selector = exists $selector_map{$quality} ? $selector_map{$quality} : $quality;

my $output = `streamlink --json '$live_url' '$selector' 2>/dev/null`;
my $exit_code = $? >> 8;

if ($exit_code != 0 || !$output) {
    my $url = `streamlink --stream-url '$live_url' '$selector' 2>/dev/null`;
    chomp($url) if defined $url;
    if ($? >> 8 != 0 || !$url) {
        emit_json("false", "streamlink", $username, "", $quality, "", "", "streamlink failed or no stream found", $timestamp, "offline");
        exit 1;
    }
    if ($json_flag eq '--json') {
        emit_json("true", "streamlink", $username, $url, $quality, "", "", "", $timestamp, "live");
    } else {
        print "$url\n";
    }
    exit 0;
}

my ($parsed_url, $author, $title);
eval {
    my $data = decode_json($output);
    $parsed_url = $data->{url} // '';
    my $streams = $data->{streams};
    if (!$parsed_url && ref($streams) eq 'HASH') {
        for my $key ('best', 'worst', keys %$streams) {
            my $value = $streams->{$key};
            if (ref($value) eq 'HASH' && exists $value->{url}) {
                $parsed_url = $value->{url};
                last;
            }
        }
    }
    my $metadata = $data->{metadata} // {};
    $author = $metadata->{author} // '';
    $title = $metadata->{title} // '';
};
if ($@) {
    emit_json("false", "streamlink", $username, "", $quality, "", "", "invalid streamlink JSON", $timestamp, "technical_error");
    exit 2;
}

if (!$parsed_url) {
    emit_json("false", "streamlink", $username, "", $quality, $author, $title, "could not extract stream URL", $timestamp, "offline");
    exit 1;
}

if ($json_flag eq '--json') {
    emit_json("true", "streamlink", $username, $parsed_url, $quality, $author, $title, "", $timestamp, "live");
} else {
    print "$parsed_url\n";
}
