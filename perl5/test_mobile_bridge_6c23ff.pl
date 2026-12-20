#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "fd594ab6baf41e59115bc9b6d76a62fe48c84200c88d3a03ef17086db0c66a51", "source_sha256": "6c23ff00768ce1330418c830e49267b41cc1b3cf0c85a0af4b35a0130c6bcc4f", "target_language": "perl5"}
# test_mobile_bridge.cjs — portiert nach perl5
# Quelle: javascript, Projects@TikTok-Live-Companion-iOS:plugin-source/scripts/test_mobile_bridge.cjs
# Erzeugt: 2026-12-20 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Spec;
use IPC::Cmd qw(can_run);

# Node's __dirname equivalent: directory containing this script.
my $dirname = dirname(abs_path(__FILE__));
my $root    = abs_path(File::Spec->catdir($dirname, File::Spec->updir()));

my $bridge_path = File::Spec->catfile($root, 'mobile-shared', 'webview-bridge.js');
my $source      = read_file_utf8($bridge_path);

# Equivalent of `new vm.Script(source, { filename: bridgePath })`:
# validate the JavaScript syntax of the bridge file. Perl ships no JS
# engine, so delegate to node when it is available and skip otherwise.
if (my $node = can_run('node')) {
    system($node, '--check', $bridge_path) == 0
        or die "Bridge script is not valid JavaScript: $bridge_path\n";
}
else {
    warn "node not found, skipping JavaScript syntax check\n";
}

assert_includes($source, 'location.hostname !== "www.tiktok.com"');
assert_includes($source, 'root.top === root');
assert_includes($source, 'if (!isTop) return');
assert_includes($source, 'MAX_MESSAGE_BYTES = 64 * 1024');
assert_includes($source, 'MAX_AUDIO_SECONDS = 12');
assert_includes($source, 'QUICK_RECOVER_RELOAD_COOLDOWN_MS = 400');
assert_includes($source, 'ALLOWED_COMMANDS');
assert_includes($source, '"set-auto-reconnect"');
assert_includes($source, '"set-limiter"');
assert_includes($source, '"scan-recommendations"');
assert_includes($source, '"cancel-recommendation-scan"');
assert_includes($source, 'MAX_MEDIA_URLS = 12');
assert_includes($source, 'const mediaUrls = new Map()');
assert_includes($source, 'emit("media-url"');
assert_includes($source, 'addEventListener("message"');
assert_excludes($source, '.send =');
assert_excludes($source, 'document.cookie');
assert_excludes($source, 'localStorage');
assert_includes($source, 'FORCE_RETURN_KEY = "tlc-force-return"');
assert_includes($source, 'sessionStorage.getItem(FORCE_RETURN_KEY)');
assert_excludes($source, 'sessionStorage.clear');
assert_excludes($source, 'innerHTML');

my @copies = (
    File::Spec->catfile($root, File::Spec->updir(), 'mobile', 'ios', 'Resources', 'webview-bridge.js'),
);
if (defined $ENV{TLC_ANDROID_ROOT} && $ENV{TLC_ANDROID_ROOT} ne '') {
    push @copies, File::Spec->catfile(
        $ENV{TLC_ANDROID_ROOT}, 'mobile', 'android', 'app', 'src', 'main', 'res', 'raw', 'webview_bridge.js'
    );
}

for my $copy (@copies) {
    my $copy_source = read_file_utf8($copy);
    $copy_source eq $source
        or die "Bridge copy drifted: $copy\n";
}

print "PASS: mobile bridge origin, main-frame, size, command, audio-duration and storage guards\n";

sub read_file_utf8 {
    my ($path) = @_;
    open my $fh, '<:utf8', $path
        or die "Cannot open '$path': $!\n";
    my $content = do { local $/; <$fh> };
    close $fh
        or die "Cannot close '$path': $!\n";
    return defined $content ? $content : '';
}

sub assert_includes {
    my ($haystack, $needle) = @_;
    index($haystack, $needle) >= 0
        or die "Assertion failed: source must include <$needle>\n";
    return;
}

sub assert_excludes {
    my ($haystack, $needle) = @_;
    index($haystack, $needle) < 0
        or die "Assertion failed: source must not include <$needle>\n";
    return;
}
