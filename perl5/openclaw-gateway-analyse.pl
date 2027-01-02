#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "33f75b43ff1ca0a498f4784127c9fe0d9cab8ec9891d19d418f190c9cf964998", "source_sha256": "a4d351e4c3dad9a919cecf089b6b2af2edbda15d418fad836696f0ce9c8250d3", "target_language": "perl5"}
# openclaw-gateway-analyse.py — portiert nach perl5
# Quelle: python, Manager: openclaw-gateway-analyse.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Path qw(make_path);
use Getopt::Long;
use Exception::Class qw(Exception);

my $p = do {
    my $arg = shift @ARGV;
    if (defined $arg && -e $arg) {
        $arg;
    } else {
        '/home/openclaw/.openclaw/workspace/OPENCLAW-GATEWAY-DIAGNOSE.md';
    }
};

if (-l $p || !-f $p) {
    die "Kein regulärer Bericht\n";
}

my $s = do {
    local $/;
    open my $fh, '<:encoding(UTF8)', $p or die "Cannot open file: $!";
    <$fh>;
};

if (!($s =~ m/^## (\d\d) /gm && scalar(grep { $_ eq sprintf("%02d", $_) } map { $_ = int($_); $_ < 43 ? sprintf("%02d", $_) : () } (1..42)) == 42) ||
    $s !~ m/\n## Diagnose abgeschlossen\s+\*\*Endzeit:\*\* [0-9T:+-]+\s*$/) {
    die "Bericht unvollständig oder Format unbekannt\n";
}

my @a = split(/^## \d\d /m, $s);

print "42 Abschnitte", substr($s, -1), "\n";

for my $i (3, 42) {
    for my $l (split /\n/, $a[$i]) {
        if ($l =~ /^top -|%Cpu|Mem:|Swap:/ || $l =~ /llama-server$/) {
            print substr($l, 0, 170), "\n";
        }
    }
}

for my $i (17, 18, 19) {
    my @matches = ($a[$i] =~ /OLLAMA_KEEP_ALIVE=([0-9a-z.]+)/g);
    print "$i", join(" ", @matches), "\n";
}

my %counts;
for my $l (split /\n/, $a[26]) {
    next unless $l !~ /\[GIN\]/ && $l =~ /"\/api\/chat"/;
    my @x = map { s/^\s+//r; s/\s+$//r; $_ } split /\|/, $l;
    if (scalar(@x) >= 5) {
        $counts{$x[3] . ',' . $x[1] . ',' . $x[2]}++;
    }
}

print "Ollama /api/chat", scalar(values %counts), "\n";

my %ip_status_counts;
for my $k (keys %counts) {
    my ($ip, $status, $time) = split /,/, $k;
    $ip_status_counts{"$ip,$status"}++;
}

for my $key (sort keys %ip_status_counts) {
    my ($ip, $status) = split /,/, $key;
    my @times = grep { $_ =~ /^$ip,$status,/ } keys %counts;
    print "$ip", $status, scalar(@times), join(" ", map { substr($_, length($ip) + length($status) + 1) } @times), "\n";
}

print "node.invoke um 600 s", scalar(($a[30] =~ /node\.invoke 600\d{3}ms/g)), "\n";

print "OOM-Treffer", scalar(($a[40] =~ /oom-kill|killed process|out of memory/gi)), "\n";
