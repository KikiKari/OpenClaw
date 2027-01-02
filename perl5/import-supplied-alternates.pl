#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "f396a61bd14df78431b0a6aa94986eef443d692d72c5aebee5fbe6ec209c2b36", "source_sha256": "f7a76c5c3640a654941302a74483ed8a4f96f262c1a99d2bcf71a750adf4df23", "target_language": "perl5"}
# import-supplied-alternates.py — portiert nach perl5
# Quelle: python, Manager: import-supplied-alternates.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Path qw(make_path);
use Getopt::Long;
use Exception::Class;
use JSON;
use utf8;
binmode(STDIN, ':utf8');
binmode(STDOUT, ':utf8');

my $text = '';
eval {
    my $path = '/home/openclaw/.openclaw/workspace/media/inbound/openclaw-staged-4a0f3da0-ea5e-41ad-8527-5aa869e3cd3c/input-pasted-text-1794659088476---c114e4ae-c1fe-4fd6-af63-306d179bafb7.txt';
    open(my $fh, '<:encoding(UTF-8)', $path) or die "Cannot open file $path: $!";
    local $/;
    $text = <$fh>;
    close($fh);
};
if ($@) {
    my $e = Exception::Class->new("Failed to read input file");
    $e->add_message($@);
    die $e->message;
}

my %patterns = (
    'ELEVENLABS_CODEX_API_KEY' => qr/(?m)^für codex:\s*(sk_[A-Za-z0-9]+)\s*$/,
    'GH_CODEX_FINE_GRAINED_PAT' => qr/(?m)^Codex=(github_pat_[A-Za-z0-9_]+)\s*$/,
    'BANANA_TOKEN_ALT' => qr/(?m)^ALT BANANA_TOKEN="([^"\n]+)"/,
    'CLAUDE_SECRET_VAULT' => qr/(?m)^claude secret-vault\s*\n([^\s]+)/,
    'LINEAR_API_ATTACHMENT' => qr/(?m)^(lin_api_[A-Za-z0-9]+)\s*$/,
    'LINEAR_API_ALT' => qr/(?m)^Linear_API="([^"\n]+)"/,
);

my %values;
for my $name (keys %patterns) {
    my $pattern = $patterns{$name};
    my @matches = ($text =~ /$pattern/g);
    if (@matches != 1) {
        die "Unable to uniquely identify $name; no import performed.";
    }
    $values{$name} = $matches[0];
}

my $payload = '';
for my $name (sort keys %values) {
    my $value = $values{$name};
    $payload .= "$name=" . encode_json($value) . "\n";
}

eval {
    system('openclaw', 'secrets', 'store', 'import', '--from', '-', '--kind', 'secret', '--yes');
};
if ($?) {
    die "Import failed; values withheld.";
}

print "Imported: " . join(', ', sort keys %values) . "\n";
