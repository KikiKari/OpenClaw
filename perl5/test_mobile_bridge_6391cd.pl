#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "c50217c4ec5e696d08c6e4dab6acc8c08a436faa194ef69dbd4d719220776c29", "source_sha256": "6391cdc2962b097d9208e2eef66b237304295896cafd28cf842ae9aba661ce2f", "target_language": "perl5"}
# test_mobile_bridge.cjs — portiert nach perl5
# Quelle: javascript, Projects@TikTok-Live-Companion-Android:plugin-source/scripts/test_mobile_bridge.cjs
# Erzeugt: 2026-12-20 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use FindBin qw($Bin);
use File::Spec;

sub assert_ok {
    my ($cond, $msg) = @_;
    die "Assertion failed: $msg\n" unless $cond;
}

sub assert_equal {
    my ($got, $expected, $msg) = @_;
    die "$msg\n" unless defined $got && defined $expected && $got eq $expected;
}

sub assert_contains {
    my ($haystack, $needle) = @_;
    assert_ok(index($haystack, $needle) >= 0, "missing: $needle");
}

sub assert_not_contains {
    my ($haystack, $needle) = @_;
    assert_ok(index($haystack, $needle) < 0, "unexpected: $needle");
}

sub read_file {
    my ($path) = @_;
    open my $fh, '<', $path or die "Cannot open $path: $!\n";
    local $/;
    my $content = <$fh>;
    $content = '' unless defined $content;
    close $fh or die "Cannot close $path: $!\n";
    return $content;
}

my $root = File::Spec->rel2abs(File::Spec->catdir($Bin, '..'));
my $bridge_path = File::Spec->catfile($root, 'mobile-shared', 'webview-bridge.js');
my $source = read_file($bridge_path);

my $status = system('node', '--check', $bridge_path);
if ($status == -1) {
    die "Cannot run node for syntax check: $!\n";
}
if ($status != 0) {
    die "Syntax check failed for $bridge_path\n";
}

assert_contains($source, 'location.hostname !== "www.tiktok.com"');
assert_contains($source, 'root.top === root');
assert_contains($source, 'if (!isTop) return');
assert_contains($source, 'MAX_MESSAGE_BYTES = 64 * 1024');
assert_contains($source, 'MAX_AUDIO_SECONDS = 12');
assert_contains($source, 'QUICK_RECOVER_RELOAD_COOLDOWN_MS = 400');
assert_contains($source, 'ALLOWED_COMMANDS');
assert_contains($source, '"set-auto-reconnect"');
assert_contains($source, '"set-limiter"');
assert_contains($source, '"scan-recommendations"');
assert_contains($source, '"cancel-recommendation-scan"');
assert_contains($source, 'MAX_MEDIA_URLS = 12');
assert_contains($source, 'const mediaUrls = new Map()');
assert_contains($source, 'emit("media-url"');
assert_contains($source, 'addEventListener("message"');
assert_not_contains($source, '.send =');
assert_not_contains($source, 'document.cookie');
assert_not_contains($source, 'localStorage');
assert_contains($source, 'FORCE_RETURN_KEY = "tlc-force-return"');
assert_contains($source, 'sessionStorage.getItem(FORCE_RETURN_KEY)');
assert_not_contains($source, 'sessionStorage.clear');
assert_not_contains($source, 'innerHTML');

my @copies;
if (defined $ENV{TLC_IOS_ROOT} && length $ENV{TLC_IOS_ROOT}) {
    push @copies, File::Spec->catfile(
        $ENV{TLC_IOS_ROOT}, 'mobile', 'ios', 'Resources', 'webview-bridge.js'
    );
}
push @copies, File::Spec->catfile(
    $root, '..', 'mobile', 'android', 'app', 'src', 'main', 'res', 'raw', 'webview_bridge.js'
);

for my $copy (@copies) {
    my $copy_source = read_file($copy);
    assert_equal($copy_source, $source, "Bridge copy drifted: $copy");
}

print "PASS: mobile bridge origin, main-frame, size, command, audio-duration and storage guards\n";
