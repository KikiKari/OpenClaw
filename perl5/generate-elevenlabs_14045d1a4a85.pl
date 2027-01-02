#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "a9154c5f8adee3e601755e348fce734759b5a4dd9c3bfc59c20ae0886f59a2a1", "source_sha256": "4112b3dbe78c8a495b73f6feaebe05ada553911d2e25f6bd1e2e4d704a6ac1b6", "target_language": "perl5"}
# generate-elevenlabs.mjs — portiert nach perl5
# Quelle: javascript, Onboarding@main:scripts/generate-elevenlabs.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;

use FindBin qw($RealBin);
use File::Spec;
use File::Path qw(make_path);
use HTTP::Tiny;
use JSON::PP ();

binmode STDOUT, ':encoding(UTF-8)';

my $key = $ENV{ELEVENLABS_API_KEY};
my $voiceId = (defined $ENV{ELEVENLABS_VOICE_ID} && $ENV{ELEVENLABS_VOICE_ID} ne '')
    ? $ENV{ELEVENLABS_VOICE_ID}
    : 'JBFqnCBsd6RMkjVDRZzb';

if (!defined $key || $key eq '') {
    die "ELEVENLABS_API_KEY fehlt.\n";
}

my $text = "Neun Projekte. Zwei Plattformen. Ein Ort, an dem Ideen verbunden und weiterentwickelt werden.";

my $json = JSON::PP->new->utf8;

my $url = "https://api.elevenlabs.io/v1/text-to-speech/$voiceId?output_format=mp3_44100_128";

my $body = $json->encode({
    text => $text,
    model_id => 'eleven_multilingual_v2',
    voice_settings => {
        stability => 0.58,
        similarity_boost => 0.72,
        style => 0.18,
        use_speaker_boost => JSON::PP::true,
    },
});

my $http = HTTP::Tiny->new(verify_SSL => 1);
my $response = $http->post($url, {
    headers => {
        'xi-api-key' => $key,
        'Content-Type' => 'application/json',
    },
    content => $body,
});

if (!$response->{success}) {
    die "ElevenLabs fehlgeschlagen: " . $response->{status} . "\n";
}

my $audio_dir = File::Spec->catdir($RealBin, '..', 'public', 'audio');
my $mp3_path = File::Spec->catfile($audio_dir, 'project-narration.mp3');
my $result_path = File::Spec->catfile($RealBin, '..', 'media-production', 'elevenlabs-result.json');

make_path($audio_dir);

open my $afh, '>:raw', $mp3_path or die "Kann $mp3_path nicht schreiben: $!\n";
print {$afh} $response->{content};
close $afh or die "Kann $mp3_path nicht schliessen: $!\n";

my $result = "{\n";
$result .= '  "model": ' . $json->encode('eleven_multilingual_v2') . ",\n";
$result .= '  "voiceId": ' . $json->encode($voiceId) . ",\n";
$result .= '  "characters": ' . length($text) . ",\n";
$result .= '  "text": ' . $json->encode($text) . ",\n";
$result .= '  "output": ' . $json->encode('public/audio/project-narration.mp3') . "\n";
$result .= "}";

open my $rfh, '>:raw', $result_path or die "Kann $result_path nicht schreiben: $!\n";
print {$rfh} $result;
close $rfh or die "Kann $result_path nicht schliessen: $!\n";

print "ElevenLabs abgeschlossen: " . length($text) . " Zeichen.\n";
