#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "cd89588da65f938747fe7802cb3cf1745fc54e21de211ec9e7de370f19238887", "source_sha256": "cd0bfcd0719418f4f0877e7488a8136ca9e8ba296aaaf669b43c7da1dca0f581", "target_language": "perl5"}
# test-built-bundled-channel-entry-smoke.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/test-built-bundled-channel-entry-smoke.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use feature 'say';
use JSON;
use File::Basename;
use File::Spec;
use Cwd qw(abs_path);
use Exporter;
use Test::More;
use FindBin;
use lib "$FindBin::Bin/../lib";

$ENV{OPENCLAW_DISABLE_BUNDLED_ENTRY_SOURCE_FALLBACK} //= "1";

sub parse_args {
    my ($argv) = @_;
    my $package_root = $ENV{OPENCLAW_BUNDLED_CHANNEL_SMOKE_ROOT};

    for my $i (0..$#$argv) {
        my $arg = $argv->[$i];
        if ($arg eq "--package-root") {
            $package_root = $argv->[$i+1];
            $i++;
            next;
        }
        if ($arg =~ /^--package-root=(.+)$/) {
            $package_root = $1;
            next;
        }
        die "unknown argument: $arg";
    }

    $package_root //= abs_path(File::Spec->rel2abs(File::Basename::dirname($0) . "/.."));
    return { packageRoot => $package_root };
}

my $args = parse_args([@ARGV]);
my $package_root = $args->{packageRoot};
my $dist_extensions_root = File::Spec->catdir($package_root, "dist", "extensions");

sub import_built_module {
    my ($absolute_path) = @_;
    require $absolute_path;
    return \%{$absolute_path . "::"};
}

sub read_json {
    my ($pathname) = @_;
    local $/;
    open my $fh, "<", $pathname or die "Cannot open $pathname: $!";
    my $json = <$fh>;
    close $fh;
    return decode_json($json);
}

sub extension_entry_to_dist_filename {
    my ($entry) = @_;
    $entry =~ s/^\.\///;
    $entry =~ s/\.[^.]+$/.js/;
    return $entry;
}

sub collect_bundled_channel_entry_files {
    my @files;
    opendir my $dh, $dist_extensions_root or die "Cannot open $dist_extensions_root: $!";
    while (readdir $dh) {
        next unless -d File::Spec->catdir($dist_extensions_root, $_);
        my $extension_root = File::Spec->catdir($dist_extensions_root, $_);
        my $package_json_path = File::Spec->catfile($extension_root, "package.json");

        next unless -e $package_json_path;
        my $package_json = read_json($package_json_path);

        next unless $package_json->{openclaw}->{channel};

        my @extension_entries = @{$package_json->{openclaw}->{extensions} || ["./index.ts"]};
        foreach my $entry (@extension_entries) {
            next unless defined $entry && length $entry;
            push @files, {
                id => $_,
                kind => "channel",
                path => File::Spec->catfile($extension_root, extension_entry_to_dist_filename($entry)),
            };
        }

        if (defined $package_json->{openclaw}->{setupEntry} && length $package_json->{openclaw}->{setupEntry}) {
            push @files, {
                id => $_,
                kind => "setup",
                path => File::Spec->catfile($extension_root, extension_entry_to_dist_filename($package_json->{openclaw}->{setupEntry})),
            };
        }

        my $channel_entry_path = File::Spec->catfile($extension_root, "channel-entry.js");
        if (-e $channel_entry_path) {
            push @files, {
                id => $_,
                kind => "channel",
                path => $channel_entry_path,
            };
        }
    }
    closedir $dh;

    @files = sort {
        "$a->{id}:$a->{kind}:$a->{path}" cmp "$b->{id}:$b->{kind}:$b->{path}"
    } @files;

    return @files;
}

sub assert_secret_contract_shape {
    my ($secrets, $context) = @_;
    ok($secrets && ref($secrets) eq 'HASH', "$context: missing secrets contract");
    ok(defined $secrets->{collectRuntimeConfigAssignments} && ref($secrets->{collectRuntimeConfigAssignments}) eq 'CODE',
       "$context: collectRuntimeConfigAssignments must be a function");
    ok(ref($secrets->{secretTargetRegistryEntries}) eq 'ARRAY',
       "$context: secretTargetRegistryEntries must be an array");
}

sub assert_entry_file_exists {
    my ($entry) = @_;
    ok(-e $entry->{path}, "$entry->{id} $entry->{kind} entry missing from packed dist: $entry->{path}");
}

sub smoke_channel_entry {
    my ($entry_file) = @_;
    assert_entry_file_exists($entry_file);
    my $module = import_built_module($entry_file->{path});
    my $entry = $module->{default};

    is($entry->{kind}, "bundled-channel-entry", "$entry_file->{id} channel entry kind mismatch");
    ok(defined $entry->{loadChannelPlugin} && ref($entry->{loadChannelPlugin}) eq 'CODE',
       "$entry_file->{id} channel entry missing loadChannelPlugin");

    my $plugin = $entry->{loadChannelPlugin}->();
    is($plugin->{id}, $entry_file->{id}, "$entry_file->{id} channel plugin failed to load");

    if (defined $entry->{loadChannelSecrets}) {
        assert_secret_contract_shape($entry->{loadChannelSecrets}->(), "$entry_file->{id} channel entry packaged secrets");
    }
}

sub smoke_setup_entry {
    my ($entry_file) = @_;
    assert_entry_file_exists($entry_file);
    my $module = import_built_module($entry_file->{path});
    my $entry = $module->{default};

    unless ($entry->{kind} eq "bundled-channel-setup-entry") {
        return 0;
    }

    is($entry->{kind}, "bundled-channel-setup-entry", "$entry_file->{id} setup entry kind mismatch");
    ok(defined $entry->{loadSetupPlugin} && ref($entry->{loadSetupPlugin}) eq 'CODE',
       "$entry_file->{id} setup entry missing loadSetupPlugin");

    my $plugin = $entry->{loadSetupPlugin}->();
    is($plugin->{id}, $entry_file->{id}, "$entry_file->{id} setup plugin failed to load");

    if (defined $entry->{loadSetupSecrets}) {
        assert_secret_contract_shape($entry->{loadSetupSecrets}->(), "$entry_file->{id} setup entry packaged secrets");
    }
    return 1;
}

my @entry_files = collect_bundled_channel_entry_files();
my ($channel_count, $setup_count, $legacy_setup_count) = (0, 0, 0);

foreach my $entry_file (@entry_files) {
    if ($entry_file->{kind} eq "channel") {
        smoke_channel_entry($entry_file);
        $channel_count++;
        next;
    }
    if (smoke_setup_entry($entry_file)) {
        $setup_count++;
    } else {
        $legacy_setup_count++;
    }
}

ok($channel_count > 0, "no bundled channel entries found");
print STDERR "[build-smoke] bundled channel entry smoke passed packageRoot=$package_root channel=$channel_count setup=$setup_count legacySetup=$legacy_setup_count\n";
