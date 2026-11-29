#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "7eda438e55e674eabb837a8afe22931162672fd9ee40e1756644c0d4cd9bb452", "source_sha256": "e3a70dc12204181e113d6bd10329e4a0d699a4c3922e73906b5348e1fc3fd07a", "target_language": "perl5"}
# check-no-raw-channel-fetch.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-channel-fetch.mjs
# Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Find;
use File::Spec;
use Cwd 'abs_path';

# Temporary allowlist for legacy callsites. New raw fetch callsites in channel/plugin runtime
# code should be rejected and migrated to fetchWithSsrFGuard/shared channel helpers.
my %allowedRawFetchCallsites = map { $_ => 1 } (
    "bluebubbles:src/test-harness.ts:128",
    "bluebubbles:src/types.ts:181",
    "browser:src/browser/cdp.helpers.ts:268",
    "browser:src/browser/client-fetch.ts:192",
    "browser:src/browser/test-fetch.ts:24",
    "browser:src/browser/test-fetch.ts:27",
    "chutes:models.ts:535",
    "chutes:models.ts:542",
    "discord:src/monitor/gateway-plugin.ts:322",
    "discord:src/monitor/gateway-plugin.ts:360",
    "discord:src/voice-message.ts:298",
    "discord:src/voice-message.ts:333",
    "elevenlabs:speech-provider.ts:295",
    "elevenlabs:tts.ts:116",
    "feishu:src/monitor.webhook.test-helpers.ts:25",
    "github-copilot:login.ts:48",
    "github-copilot:login.ts:80",
    "googlechat:src/auth.ts:83",
    "huggingface:models.ts:142",
    "kilocode:provider-models.ts:130",
    "matrix:src/matrix/sdk/transport.ts:112",
    "microsoft-foundry:onboard.ts:479",
    "microsoft:speech-provider.ts:132",
    "minimax:oauth.ts:66",
    "minimax:oauth.ts:107",
    "minimax:tts.ts:52",
    "msteams:src/graph.ts:47",
    "msteams:src/sdk.ts:329",
    "msteams:src/sdk.ts:370",
    "ollama:src/stream.ts:649",
    "openai:tts.ts:133",
    "qa-channel:src/bus-client.ts:41",
    "qa-channel:src/bus-client.ts:221",
    "qa-lab:src/docker-up.runtime.ts:274",
    "qa-lab:src/gateway-child.ts:489",
    "qa-lab:src/suite.ts:330",
    "qa-lab:src/suite.ts:341",
    "qa-lab:web/src/app.ts:15",
    "qa-lab:web/src/app.ts:23",
    "qa-lab:web/src/app.ts:31",
    "qqbot:src/api.ts:102",
    "qqbot:src/api.ts:237",
    "qqbot:src/stt.ts:81",
    "qqbot:src/tools/channel.ts:180",
    "qqbot:src/utils/audio-convert.ts:377",
    "signal:src/install-signal-cli.ts:224",
    "slack:src/monitor/media.ts:96",
    "slack:src/monitor/media.ts:115",
    "slack:src/monitor/media.ts:120",
    "tlon:src/tlon-api.ts:185",
    "tlon:src/tlon-api.ts:235",
    "tlon:src/tlon-api.ts:289",
    "venice:models.ts:552",
    "vercel-ai-gateway:models.ts:181",
    "voice-call:src/providers/twilio/api.ts:23",
);

my @sourceRoots = ("src/channels", "src/routing", "src/line", "extensions");
my @extraTestSuffixes = (".browser.test.ts", ".node.test.ts");

sub bundled_plugin_callsite {
    my ($plugin, $file, $line) = @_;
    return "$plugin:$file:$line";
}

sub is_raw_fetch_call {
    my ($line) = @_;
    # Check for direct fetch() call
    return 1 if $line =~ /\bfetch\s*\(/ && $line !~ /fetchWithSsrFGuard/;
    # Check for globalThis.fetch() call
    return 1 if $line =~ /\bglobalThis\.fetch\s*\(/ && $line !~ /fetchWithSsrFGuard/;
    return 0;
}

sub find_raw_fetch_call_lines {
    my ($content, $fileName) = @_;
    my @lines = split(/\n/, $content);
    my @result_lines;
    
    for my $i (0 .. $#lines) {
        my $line_num = $i + 1;
        my $line = $lines[$i];
        
        if (is_raw_fetch_call($line)) {
            push @result_lines, $line_num;
        }
    }
    
    return @result_lines;
}

sub process_file {
    my ($file_path) = @_;
    open my $fh, '<', $file_path or die "Cannot open file $file_path: $!";
    my $content = do { local $/; <$fh> };
    close $fh;
    
    my @lines = find_raw_fetch_call_lines($content, $file_path);
    my $relative_path = $file_path;
    
    for my $line_num (@lines) {
        my $callsite = "$relative_path:$line_num";
        # Create a simplified callsite identifier for matching against allowlist
        my $simple_callsite = $relative_path;
        $simple_callsite =~ s/^.*?(src\/(?:channels|routing|line)|extensions)/$1/;
        $simple_callsite = "$simple_callsite:$line_num";
        
        # Convert path to match the format in allowlist
        $simple_callsite =~ s/^(src\/(?:channels|routing|line)|extensions)\///;
        $simple_callsite = "unknown:$simple_callsite" unless $simple_callsite =~ /:/;
        
        unless ($allowedRawFetchCallsites{$simple_callsite}) {
            print "Found raw fetch() usage in channel/plugin runtime sources outside allowlist:\n";
            print "$file_path:$line_num\n";
            print "Use fetchWithSsrFGuard() or existing channel/plugin SDK wrappers for network calls.\n";
            exit 1;
        }
    }
}

sub wanted {
    my $file = $_;
    return unless -f $file;
    return unless $file =~ /\.ts$/;
    return if $file =~ /\.d\.ts$/;
    
    # Skip test files unless they have specific suffixes we want to check
    if ($file =~ /\.test\.ts$/ && !grep { $file =~ /\Q$_\E$/ } @extraTestSuffixes) {
        return;
    }
    
    process_file($File::Find::name);
}

sub main {
    my $script_dir = dirname(abs_path($0));
    chdir($script_dir) or die "Cannot change directory to $script_dir: $!";
    
    for my $root (@sourceRoots) {
        if (-d $root) {
            find(\&wanted, $root);
        }
    }
}

use File::Basename;
main() unless caller;
