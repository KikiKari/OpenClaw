#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "79894368f414e05f9b1dae865ff014153eed80371b324b0afcf739f63e8fa72a", "source_sha256": "0a86c190e36a7131252f54b73542b2e9f42f2b23547cdb5530f47c8477226123", "target_language": "perl5"}
# channel_status.py — portiert nach perl5
# Quelle: python, workspace@local:skills/channel-status-agent/scripts/channel_status.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON qw(decode_json);
use File::Path qw(make_path);
use File::Basename qw(dirname);
use POSIX qw(strftime);

=head1 NAME

Channel Status Agent - Automatische Status-Updates

=cut

# Konfiguration
my $WORKSPACE = "/home/openclaw/.openclaw/workspace";
my $LOGS_DB = "$WORKSPACE/db/logs.db";
my $CONFIG_FILE = "$WORKSPACE/config/channel-status.json";
my $LOG_FILE = "$WORKSPACE/logs/channel-status.log";

sub log_message {
    my ($message, $level) = @_;
    $level //= "INFO";
    my $timestamp = strftime '%Y-%m-%d %H:%M:%S', localtime;
    my $entry = "[$timestamp] [$level] $message\n";
    print $entry;
    open(my $fh, '>>', $LOG_FILE) or die "Could not open '$LOG_FILE' $!";
    print $fh $entry;
    close $fh;
}

my %NODE_NAMES = (
    "node2" => {"openclaw-node2", "arm64-node", "v2202604104722449961", "v2202604104722449961.taild25fea.ts.net", "100.82.198.122"},
    "node3" => {"openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125"},
    "node4" => {"openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39"},
    "node5" => {"openclaw-node5"},
    "node6" => {"openclaw-node6"},
);

sub fetch_node_status {
    # Return mapped OpenClaw connection states; undef indicates lookup failure.
    eval {
        my $cmd = "timeout 10 openclaw nodes status --json";
        my $output = `$cmd`;
        die "Command failed: $!" if $? != 0;

        my $payload = decode_json($output);
        die "Invalid payload structure" unless ref($payload) eq 'HASH' && exists $payload->{nodes};

        my %states = map { $_ => 0 } keys %NODE_NAMES;
        for my $item (@{$payload->{nodes}}) {
            next unless ref($item) eq 'HASH';
            my %names = map { lc($item->{$_} // "") => 1 } qw(displayName nodeId remoteIp);
            for my $node (keys %NODE_NAMES) {
                for my $alias (%{$NODE_NAMES{$node}}) {
                    if (exists $names{lc($alias)}) {
                        $states{$node} = 1 if $item->{connected};
                        last;
                    }
                }
            }
        }
        $states{"node1"} = 1;  # successful Gateway status request
        return \%states;
    };
    return undef if $@;
}

sub get_system_status {
    # Sammelt System-Status
    my %status = (
        timestamp => strftime('%Y-%m-%dT%H:%M:%S', localtime),
        nodes     => {},
        agents    => {},
        system    => {}
    );

    # Verbindungslage aus der Gateway-Statusliste; keine statischen Online-Werte.
    my $states = fetch_node_status();
    my %names = (
        "node1" => "Gateway",
        "node2" => "Node2",
        "node3" => "Node3",
        "node4" => "Redmi",
        "node5" => "Lenovo",
        "node6" => "Lenovo (Docker)"
    );
    for my $node (keys %names) {
        $status{nodes}{$node} = {
            name   => $names{$node},
            status => defined $states ? ($states->{$node} ? "online" : "offline") : "unknown"
        };
    }

    # Agent-Status aus Cron
    eval {
        my $cron_output = `crontab -l 2>/dev/null`;
        my @lines = split /\n/, $cron_output;
        my $count = grep {!/^\s*#/ && /\S/} @lines;
        $status{agents}{active_crons} = $count;
    };
    if ($@) {
        $status{agents}{active_crons} = "unknown";
    }

    # System-Metriken
    eval {
        # Disk usage
        my $df_output = `df -h /`;
        for my $line (split /\n/, $df_output) {
            if ($line =~ m|/| && $line =~ /%/) {
                my @parts = split /\s+/, $line;
                $status{system}{disk_used} = $parts[4];
                last;
            }
        }

        # RAM usage
        my $free_output = `free -h`;
        for my $line (split /\n/, $free_output) {
            if ($line =~ /Mem:/) {
                my @parts = split /\s+/, $line;
                $status{system}{ram_total} = $parts[1];
                $status{system}{ram_used} = $parts[2];
                last;
            }
        }
    };

    return \%status;
}

sub format_daily_status {
    my ($status) = @_;
    my $nodes = $status->{nodes};
    my $online = scalar grep { $_->{status} eq "online" } values %$nodes;

    my $message = "📊 **Täglicher Status-Report**\n";
    $message .= "🗓️ " . strftime('%Y-%m-%d %H:%M', localtime) . "\n\n";
    $message .= "**🖥️ Nodes ($online/" . scalar(keys %$nodes) . " online):**\n";

    for my $node_id (sort keys %$nodes) {
        my $info = $nodes->{$node_id};
        my $emoji = $info->{status} eq "online" ? "🟢" : $info->{status} eq "offline" ? "🔴" : "🟡";
        $message .= "$emoji $info->{name}: $info->{status}";
        if (exists $info->{reason}) {
            $message .= " ($info->{reason})";
        }
        $message .= "\n";
    }

    $message .= "\n**🤖 Agents:**\n";
    $message .= "Aktive Cron-Jobs: $status->{agents}{active_crons}\n";

    if (exists $status->{system}{disk_used}) {
        $message .= "\n**💾 System:**\n";
        $message .= "Disk: $status->{system}{disk_used} belegt\n";
        $message .= "RAM: $status->{system}{ram_used} / $status->{system}{ram_total}\n";
    }

    return $message;
}

sub format_weekly_status {
    my ($status) = @_;
    my @lines = (
        "📈 **Wöchentlicher Report**",
        "📅 Woche " . strftime('%V', localtime) . " - " . strftime('%Y', localtime),
        "",
        "**Nodes:**"
    );
    push @lines, "- $_->{name}: $_->{status}" for values %{$status->{nodes}};
    return join("\n", @lines) . "\n";
}

sub send_to_channel {
    my ($message, $channel_type, $channel_id) = @_;
    $channel_type //= "telegram";
    $channel_id //= "-1002381931352";

    if ($channel_type eq "telegram") {
        # Nutze OpenClaw message tool
        my $cmd = "openclaw message send --target '$channel_id' --message '" . quotemeta($message) . "'";
        my $result = system($cmd);
        if ($result == 0) {
            log_message("Message sent to $channel_type $channel_id");
            return 1;
        } else {
            log_message("Failed to send message", "ERROR");
            return 0;
        }
    } else {
        log_message("Channel type $channel_type not implemented", "WARN");
        return 0;
    }
}

sub main {
    use Getopt::Long;
    my %args;
    GetOptions(\%args,
        'type=s',
        'message=s',
        'channel=s',
        'dry-run'
    ) or die "Error in command line arguments\n";

    die "Missing --type argument\n" unless $args{type};
    die "Invalid --type value\n" unless $args{type} =~ /^(daily|weekly|alert)$/;

    $args{channel} //= '-1002381931352';

    log_message("Starting $args{type} status update");

    # Status sammeln
    my $status = get_system_status();

    # Message formatieren
    my $message;
    if ($args{type} eq 'daily') {
        $message = format_daily_status($status);
    } elsif ($args{type} eq 'weekly') {
        $message = format_weekly_status($status);
    } elsif ($args{type} eq 'alert') {
        $message = "🚨 **ALERT**\n" . ($args{message} || 'Manual alert');
    }

    # Senden oder Dry-Run
    if ($args{'dry-run'}) {
        print "\n--- DRY RUN ---\n";
        print $message;
        print "\n--- END ---\n";
    } else {
        send_to_channel($message, "telegram", $args{channel});
    }

    log_message("Status update completed");
}

# Ensure log directory exists
make_path(dirname($LOG_FILE), {verbose => 0});

main();
