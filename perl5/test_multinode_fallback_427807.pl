#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "a0981788a87d7aebfbee2c72aa58969054f05d9b08fbdae808ea97ca30d93447", "source_sha256": "427807a362e6e00a5a3186533edce544430f9f5097e6eda1d8dac1a6ffaf2107", "target_language": "perl5"}
# test_multinode_fallback.py — portiert nach perl5
# Quelle: python, workspace@local:scripts/test_multinode_fallback.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON qw(decode_json);
use File::Spec;
use IPC::Run3 qw(run3);

=head1 NAME

Testet Multi-Node Fallback-Logik des db-maintainer
Simuliert: Worker-Node nicht erreichbar → Fallback auf lokal

=cut

my $WORKSPACE = "/home/openclaw/.openclaw/workspace";

sub check_node_reachable {
    my ($node_id) = @_;
    my %aliases = (lc($node_id) => 1);
    my %node2_names = map { $_ => 1 } (
        "openclaw-node2",
        "arm64-node",
        "v2202604104722449961",
        "v2202604104722449961.taild25fea.ts.net"
    );
    if (exists $node2_names{lc($node_id)}) {
        for my $name (keys %node2_names) {
            $aliases{$name} = 1;
        }
    }

    my @cmd = ('openclaw', 'nodes', 'status', '--json');
    my ($stdout, $stderr);
    eval {
        run3(\@cmd, \undef, \$stdout, \$stderr, { timeout => 10 });
    };
    if ($@ || !$stdout) {
        return 0;
    }

    my $payload;
    eval {
        $payload = decode_json($stdout);
    };
    if ($@) {
        return 0;
    }

    my $nodes = $payload->{nodes} // [];
    for my $node (@$nodes) {
        next unless ref($node) eq 'HASH';
        my $display_name = lc($node->{displayName} // '');
        if (exists $aliases{$display_name} && $node->{connected}) {
            return 1;
        }
    }
    return 0;
}

sub spawn_on_node {
    my ($node_id, $task) = @_;
    print "Versuche Task auf Node $node_id zu starten...\n";
    my @cmd = ('echo', "Spawned on $node_id: $task");
    my ($stdout, $stderr);
    eval {
        run3(\@cmd, \undef, \$stdout, \$stderr, { timeout => 5 });
    };
    if ($@) {
        print "❌ Node $node_id nicht erreichbar: $@\n";
        return 0;
    }
    print "✅ Erfolgreich delegiert an $node_id\n";
    return 1;
}

sub execute_locally {
    my ($task) = @_;
    print "🔄 Fallback: Führe Task lokal aus...\n";
    if ($task eq 'db_maintainer') {
        my $script_path = File::Spec->catfile($WORKSPACE, 'skills', 'db-maintainer', 'scripts', 'db_maintainer.py');
        my @cmd = ('python3', $script_path);
        my ($stdout, $stderr);
        my $exit_code = 0;
        eval {
            run3(\@cmd, \undef, \$stdout, \$stderr, { timeout => 60 });
            $exit_code = $? >> 8;
        };
        if ($@) {
            print "❌ Lokale Ausführung fehlgeschlagen: $@\n";
            return 0;
        }
        if ($exit_code == 0) {
            print "✅ Lokale Ausführung erfolgreich\n";
            return 1;
        } else {
            my $error_msg = substr($stderr // '', 0, 200);
            print "❌ Fehler: $error_msg\n";
            return 0;
        }
    }
    return 0;
}

sub main {
    print "=" x 60 . "\n";
    print "MULTI-NODE FALLBACK TEST\n";
    print "=" x 60 . "\n\n";

    # Konfiguration
    my $primary_node = 'v2202604104722449961.taild25fea.ts.net';  # Node 2
    my $task = 'db_maintainer';

    print "Primärer Node: $primary_node\n";
    print "Task: $task\n\n";

    # 1. Prüfe Node-Erreichbarkeit
    print "--- 1. Prüfe Node-Erreichbarkeit ---\n";
    if (check_node_reachable($primary_node)) {
        print "✅ Node $primary_node ist erreichbar\n";

        # 2. Versuche Delegation
        print "\n--- 2. Versuche Delegation ---\n";
        if (spawn_on_node($primary_node, $task)) {
            print "\n✅ MULTI-NODE: Task erfolgreich delegiert\n";
            return 0;
        } else {
            print "\n⚠️ Delegation fehlgeschlagen, aktiviere Fallback...\n";
        }
    } else {
        print "❌ Node $primary_node nicht erreichbar\n";
        print "🔄 Fallback wird aktiviert...\n";
    }

    # 3. Lokale Ausführung (Fallback)
    print "\n--- 3. Lokale Ausführung (Fallback) ---\n";
    if (execute_locally($task)) {
        print "\n✅ FALLBACK: Task lokal erfolgreich ausgeführt\n";
        return 0;
    } else {
        print "\n❌ FEHLER: Weder Delegation noch Fallback erfolgreich\n";
        return 1;
    }
}

exit(main());
