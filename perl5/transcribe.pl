#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "20af6dce086b760651f94c249a165773c7941a56bf25f6fbcd9fb670e19d9f7f", "source_sha256": "9c8abc93c198b77f804a6837db7baf1e85c902dc35a853c8086222a89f83fc89", "target_language": "perl5"}
# transcribe.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/skills/openai-whisper-api/scripts/transcribe.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Basename;
use File::Path qw(make_path);
use Getopt::Long qw(GetOptionsFromArray :config no_auto_abbrev no_ignore_case);
use HTTP::Request::Common qw(POST);
use JSON qw(decode_json);
use LWP::UserAgent;

sub usage {
    print STDERR <<'EOF';
Usage:
  transcribe.sh <audio-file> [--model whisper-1] [--out /path/to/out.txt] [--language en] [--prompt "hint"] [--json]
EOF
    exit 2;
}

usage() if @ARGV == 0 || $ARGV[0] eq '-h' || $ARGV[0] eq '--help';

my $in = shift @ARGV;

my ($model, $out, $language, $prompt, $json);
GetOptionsFromArray(
    \@ARGV,
    'model=s'    => \$model,
    'out=s'      => \$out,
    'language=s' => \$language,
    'prompt=s'   => \$prompt,
    'json'       => \$json,
) or usage();

$model //= 'whisper-1';
my $response_format = $json ? 'json' : 'text';

die "File not found: $in\n" unless -f $in;

my $api_key = $ENV{OPENAI_API_KEY};
die "Missing OPENAI_API_KEY\n" unless defined $api_key && $api_key ne '';

if (!$out) {
    my $base = basename($in);
    $base =~ s/\.[^.]*$//;
    $out = $base . ($response_format eq 'json' ? '.json' : '.txt');
}

my $dir = dirname($out);
make_path($dir) unless -d $dir;

my $api_base = $ENV{OPENAI_BASE_URL} // 'https://api.openai.com/v1';
$api_base =~ s/\/$//;

my @fields = (
    'file'            => [$in],
    'model'           => $model,
    'response_format' => $response_format,
);
push @fields, ('language' => $language) if defined $language && $language ne '';
push @fields, ('prompt'   => $prompt)   if defined $prompt && $prompt ne '';

my $ua = LWP::UserAgent->new;
my $req = POST(
    "$api_base/audio/transcriptions",
    Content_Type => 'form-data',
    Content      => \@fields,
    'Authorization' => "Bearer $api_key",
    'Accept'         => 'application/json',
);

my $res = $ua->request($req);
$res->is_success or die "HTTP error: " . $res->status_line . "\n";

open my $fh, '>', $out or die "Cannot write to $out: $!\n";
print $fh $res->decoded_content;
close $fh;

print "$out\n";
