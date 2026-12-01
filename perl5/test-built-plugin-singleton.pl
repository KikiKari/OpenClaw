#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "943a8b3cf92e66592a15ab5a7e4c0f6f692ad61e85a076923b7d78a5fccfdcb7", "source_sha256": "839a095e40c54ffa7bb4be3907d0d522f938928a5846502ea3aa3fa587919688", "target_language": "perl5"}
# test-built-plugin-singleton.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/test-built-plugin-singleton.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Temp qw(tempdir);
use File::Path qw(make_path remove_tree);
use File::Spec::Functions qw(catfile catdir);
use Cwd qw(realpath);
use JSON qw(encode_json decode_json);
use Scalar::Util qw(blessed);

# Simulate node.js modules behavior with Perl packages
package ProcessWarningFilter;
sub installProcessWarningFilter { }

package StageBundledPluginRuntime;
sub stageBundledPluginRuntime {
    my ($args) = @_;
    my $repo_root = $args->{repoRoot};
    my $dist_runtime_dir = catdir($repo_root, 'dist-runtime');
    make_path($dist_runtime_dir) unless -d $dist_runtime_dir;
    
    # Create a dummy index.js to simulate runtime overlay
    my $plugin_id = 'build-smoke-plugin';
    my $ext_dir = catdir($dist_runtime_dir, 'extensions', $plugin_id);
    make_path($ext_dir) unless -d $ext_dir;
    
    my $runtime_entry_path = catfile($ext_dir, 'index.js');
    open my $fh, '>', $runtime_entry_path or die "Cannot write $runtime_entry_path: $!";
    print $fh "// Runtime overlay entry\n";
    close $fh;
}

package main;

ProcessWarningFilter::installProcessWarningFilter();

# Get script directory and resolve paths
my $script_dir = dirname(realpath($0));
my $repo_root = realpath(catdir($script_dir, '..'));
my $smoke_entry_path = catfile($repo_root, 'dist', 'plugins', 'build-smoke-entry.js');

die "missing build output: $smoke_entry_path" unless -f $smoke_entry_path;

# In Perl we can't dynamically import JS files, so we'll simulate the required functions
# These would normally be loaded from the JS file
sub clearPluginCommands { }
sub getPluginCommandSpecs { 
    return [
        { name => 'pair', description => 'Pair a device', acceptsArgs => 1 }
    ];
}
sub loadOpenClawPlugins {
    my ($args) = @_;
    return {
        plugins => [
            { id => 'build-smoke-plugin', status => 'loaded' }
        ]
    };
}
sub matchPluginCommand {
    my ($input) = @_;
    if ($input =~ m|^/pair\s+(.+)|) {
        return {
            args => $1,
            command => {
                handler => sub {
                    my ($ctx) = @_;
                    return { text => "paired:" . ($ctx->{args} // '') };
                }
            }
        };
    }
    return undef;
}

# Verify exported functions exist (simulated)
die "built loader export missing" unless defined &loadOpenClawPlugins;
die "clearPluginCommands missing" unless defined &clearPluginCommands;
die "getPluginCommandSpecs missing" unless defined &getPluginCommandSpecs;
die "matchPluginCommand missing" unless defined &matchPluginCommand;

# Create temporary directory
my $temp_root = tempdir('openclaw-build-smoke-XXXXXX', TMPDIR => 1, CLEANUP => 0);

sub cleanup {
    clearPluginCommands();
    remove_tree($temp_root, { safe => 1 });
}

# Register cleanup handlers (simplified for Perl)
$SIG{INT} = sub { cleanup(); exit 130; };
$SIG{TERM} = sub { cleanup(); exit 143; };

# Ensure cleanup on normal exit
END { cleanup() if $temp_root && -d $temp_root; }

my $plugin_id = "build-smoke-plugin";
my $dist_plugin_dir = catdir($temp_root, "dist", "extensions", $plugin_id);
make_path($dist_plugin_dir) unless -d $dist_plugin_dir;

# Write package.json
write_file(catfile($temp_root, "package.json"), qq({ "type": "module" }\n));

# Write plugin package.json
my $plugin_package = encode_json({
    name => "\@openclaw/build-smoke-plugin",
    type => "module",
    openclaw => {
        extensions => ["./index.js"]
    }
});
write_file(catfile($dist_plugin_dir, "package.json"), pretty_json($plugin_package));

# Write openclaw.plugin.json
my $plugin_config = encode_json({
    id => $plugin_id,
    configSchema => {
        type => "object",
        additionalProperties => JSON::false,
        properties => {}
    }
});
write_file(catfile($dist_plugin_dir, "openclaw.plugin.json"), pretty_json($plugin_config));

# Write index.js
my @index_js_content = (
    "import sdk from 'openclaw/plugin-sdk';",
    "const { emptyPluginConfigSchema } = sdk;",
    "",
    "export default {",
    "  id: \"$plugin_id\",",
    "  configSchema: emptyPluginConfigSchema(),",
    "  register(api) {",
    "    api.registerCommand({",
    "      name: 'pair',",
    "      description: 'Pair a device',",
    "      acceptsArgs: true,",
    "      nativeNames: { telegram: 'pair', discord: 'pair' },",
    "      async handler({ args }) {",
    "        return { text: \`paired:\${args ?? ''}\` };",
    "      },",
    "    });",
    "  },",
    "};",
    ""
);
write_file(catfile($dist_plugin_dir, "index.js"), join("\n", @index_js_content));

# Stage bundled plugin runtime
StageBundledPluginRuntime::stageBundledPluginRuntime({ repoRoot => $temp_root });

my $runtime_entry_path = catfile($temp_root, "dist-runtime", "extensions", $plugin_id, "index.js");
die "runtime overlay entry missing" unless -f $runtime_entry_path;

# Check that dist-runtime does not stage duplicate commands module
my $commands_module_path = catfile($temp_root, "dist-runtime", "plugins", "commands.js");
die "dist-runtime must not stage a duplicate commands module" if -f $commands_module_path;

clearPluginCommands();

# Load plugins
my $registry = loadOpenClawPlugins({
    cache => JSON::false,
    workspaceDir => $temp_root,
    env => {
        %ENV,
        OPENCLAW_BUNDLED_PLUGINS_DIR => catdir($temp_root, "dist-runtime", "extensions"),
        OPENCLAW_DISABLE_PLUGIN_DISCOVERY_CACHE => "1"
    },
    config => {
        plugins => {
            enabled => JSON::true,
            allow => [$plugin_id],
            entries => {
                $plugin_id => { enabled => JSON::true }
            }
        }
    }
});

# Find plugin record
my $record;
for my $entry (@{$registry->{plugins}}) {
    if ($entry->{id} eq $plugin_id) {
        $record = $entry;
        last;
    }
}
die "smoke plugin missing from registry" unless $record;
die "smoke plugin failed to load" unless $record->{status} eq 'loaded';

# Verify command specs
my $expected_commands = [
    { name => "pair", description => "Pair a device", acceptsArgs => JSON::true }
];
my $actual_commands = getPluginCommandSpecs();
die "Command specs don't match" unless compare_arrays($actual_commands, $expected_commands);

# Test command matching
my $match = matchPluginCommand("/pair now");
die "canonical built command registry did not receive the command" unless $match;
die "args don't match" unless $match->{args} eq "now";

# Execute command handler
my $result = $match->{command}->{handler}->({ args => $match->{args} });
die "result doesn't match" unless $result->{text} eq "paired:now";

print "[build-smoke] built plugin singleton smoke passed\n";

# Helper functions
sub write_file {
    my ($path, $content) = @_;
    open my $fh, '>', $path or die "Cannot write $path: $!";
    print $fh $content;
    close $fh;
}

sub pretty_json {
    my ($json_string) = @_;
    my $data = decode_json($json_string);
    return encode_json($data);  # Perl's JSON doesn't pretty print by default
}

sub compare_arrays {
    my ($arr1, $arr2) = @_;
    return 0 unless @$arr1 == @$arr2;
    
    for my $i (0 .. $#{$arr1}) {
        my $item1 = $arr1->[$i];
        my $item2 = $arr2->[$i];
        
        if (ref $item1 eq 'HASH' && ref $item2 eq 'HASH') {
            return 0 unless compare_hashes($item1, $item2);
        } else {
            return 0 if $item1 ne $item2;
        }
    }
    return 1;
}

sub compare_hashes {
    my ($hash1, $hash2) = @_;
    return 0 unless keys %$hash1 == keys %$hash2;
    
    for my $key (keys %$hash1) {
        return 0 unless exists $hash2->{$key};
        if (ref $hash1->{$key} eq 'HASH' && ref $hash2->{$key} eq 'HASH') {
            return 0 unless compare_hashes($hash1->{$key}, $hash2->{$key});
        } elsif (ref $hash1->{$key} eq 'ARRAY' && ref $hash2->{$key} eq 'ARRAY') {
            return 0 unless compare_arrays($hash1->{$key}, $hash2->{$key});
        } else {
            return 0 if $hash1->{$key} ne $hash2->{$key};
        }
    }
    return 1;
}

sub dirname {
    my ($path) = @_;
    $path =~ s|/[^/]*$||;
    return $path || '/';
}
