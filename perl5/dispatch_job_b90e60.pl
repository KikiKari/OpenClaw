#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "80d49fb216be4220368ceef2eef0027b551f485ea47b13dfb5b2854fd977d82d", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "perl5"}
# dispatch_job.py — portiert nach perl5
# Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;

use Getopt::Long qw(GetOptions);
use IPC::Open3;
use IO::Select;
use JSON::PP ();
use POSIX qw(WNOHANG);
use Scalar::Util qw(looks_like_number);
use Symbol qw(gensym);
use Time::HiRes qw(time);

binmode STDOUT, ':encoding(UTF-8)';
binmode STDERR, ':encoding(UTF-8)';

sub _job_weight_bytes {
    my ($script_path, $target_langs_count) = @_;
    my @stat = stat($script_path);
    die "Cannot stat $script_path: $!" unless @stat;
    return $stat[7] * $target_langs_count;
}

# Node-Konfiguration
my %NODES = (
    node1 => { always_available => 1, capacity => 'medium', priority => 3, description => 'Gateway' },
    node2 => { always_available => 0, capacity => 'high',   priority => 1, description => 'ARM Server' },
    node3 => { always_available => 0, capacity => 'medium', priority => 4, description => 'AMD Server' },
    node4 => { always_available => 0, capacity => 'low',    priority => 5, device => 'Redmi Note 11S' },
    node5 => { always_available => 0, capacity => 'high',   priority => 2, device => 'openclaw-node5-abstractions (Lenovo)' },
    node6 => { always_available => 0, device => 'Lenovo (Docker)' },
);

my %NODE_NAMES = (
    node2 => {
        map { $_ => 1 } qw(
            openclaw-node2 arm64-node v2202604104722449961
            v2202604104722449961.taild25fea.ts.net 100.82.198.122
        )
    },
    node3 => {
        map { $_ => 1 } qw(
            openclaw-node3 openclaw-node3.taild25fea.ts.net 100.73.154.125
        )
    },
    node4 => {
        map { $_ => 1 } qw(
            openclaw-node4 redmi-note-11s redmi-note-11s.taild25fea.ts.net
            100.94.134.39
        )
    },
    node5 => {
        map { $_ => 1 } qw(
            openclaw-node5-abstractions
            7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202
        )
    },
    node6 => { 'openclaw-node6' => 1 },
);

sub _run_openclaw_status {
    my ($stdout, $stderr);
    $stderr = gensym();

    my $pid = eval {
        open3(undef, $stdout, $stderr, 'openclaw', 'nodes', 'status', '--json');
    };
    return undef if $@ || !defined $pid;

    my $selector = IO::Select->new($stdout, $stderr);
    my %buffers = (fileno($stdout) => '', fileno($stderr) => '');
    my %handles = (fileno($stdout) => $stdout, fileno($stderr) => $stderr);
    my $deadline = time() + 10;
    my $timed_out = 0;

    while ($selector->count) {
        my $remaining = $deadline - time();
        if ($remaining <= 0) {
            $timed_out = 1;
            last;
        }

        my @ready = $selector->can_read($remaining);
        next unless @ready;

        for my $fh (@ready) {
            my $fd = fileno($fh);
            my $chunk = '';
            my $read = sysread($fh, $chunk, 8192);

            if (!defined($read) || $read == 0) {
                $selector->remove($fh);
                close $fh;
                next;
            }

            $buffers{$fd} .= $chunk;
        }
    }

    if ($timed_out) {
        kill 'TERM', $pid;
        select undef, undef, undef, 0.1;
        kill 'KILL', $pid;
        close $stdout;
        close $stderr;
        waitpid($pid, 0);
        return undef;
    }

    waitpid($pid, 0);
    return undef if $? != 0;
    return $buffers{fileno($stdout)} // '';
}

sub fetch_node_status {
    my $output = _run_openclaw_status();
    return undef unless defined $output;

    my $payload = eval { JSON::PP->new->decode($output) };
    return undef if $@ || ref($payload) ne 'HASH'
        || ref($payload->{nodes}) ne 'ARRAY';

    my %states = map { $_ => 0 } keys %NODE_NAMES;

    for my $item (@{$payload->{nodes}}) {
        next unless ref($item) eq 'HASH';

        my %names;
        for my $key (qw(displayName nodeId remoteIp)) {
            my $value = exists $item->{$key} ? $item->{$key} : '';
            $value = 'None' unless defined $value;
            $names{lc("$value")} = 1;
        }

        my $connected = JSON::PP::is_bool($item->{connected})
            && $item->{connected} == JSON::PP::true;

        next unless $connected;
        for my $node (keys %NODE_NAMES) {
            for my $alias (keys %{$NODE_NAMES{$node}}) {
                if ($names{$alias}) {
                    $states{$node} = 1;
                    last;
                }
            }
        }
    }

    $states{node1} = 1; # successful Gateway status request
    return \%states;
}

sub _uuid_v4 {
    my $hex = '';
    if (open my $random, '<:raw', '/dev/urandom') {
        read($random, my $bytes, 16);
        close $random;
        $hex = unpack('H*', $bytes // '');
    }
    $hex .= sprintf('%02x', int(rand(256))) while length($hex) < 32;
    $hex = substr($hex, 0, 32);

    substr($hex, 12, 1, '4');
    my $variant = hex(substr($hex, 16, 1));
    substr($hex, 16, 1, sprintf('%x', ($variant & 0x3) | 0x8));

    return join '-', substr($hex, 0, 8), substr($hex, 8, 4),
        substr($hex, 12, 4), substr($hex, 16, 4), substr($hex, 20, 12);
}

sub _is_true {
    my ($value) = @_;
    return 0 unless defined $value;
    return $value == JSON::PP::true
        if JSON::PP::is_bool($value);
    return !ref($value) && "$value" eq '1';
}

package JobDispatcher;

use strict;
use warnings;

sub new {
    my ($class) = @_;
    return bless {}, $class;
}

sub get_job_weight {
    my ($self, $script_path, $target_langs_count) = @_;
    $target_langs_count = 1 unless defined $target_langs_count;

    return 'medium' unless -e $script_path;

    my $total_work = main::_job_weight_bytes($script_path, $target_langs_count);
    return 'heavy'  if $total_work > 50000; # > 50KB
    return 'medium' if $total_work > 10000; # > 10KB
    return 'light';
}

sub select_node {
    my ($self, $job_weight) = @_;

    my @preferred;
    if ($job_weight eq 'heavy') {
        @preferred = qw(node1 node2 node5 node6);
    } elsif ($job_weight eq 'medium') {
        @preferred = qw(node1 node2 node3 node6);
    } elsif ($job_weight eq 'light') {
        @preferred = qw(node2 node1 node3 node4);
    } else {
        die "Unknown job weight: $job_weight";
    }

    my $states = main::fetch_node_status();
    for my $node_id (@preferred) {
        return $node_id if $states && $states->{$node_id};
    }
    return undef; # no verified reachable node
}

sub check_node_available {
    my ($self, $node_id) = @_;
    my $states = main::fetch_node_status();
    return $states && $states->{$node_id} ? 1 : 0;
}

sub execute_translation {
    my ($self, $job, $transport) = @_;
    return main::execute_translation($job, $transport);
}

sub _check_mobile_online {
    my ($self) = @_;
    return $self->check_node_available('node4');
}

sub dispatch {
    my ($self, $job_script, $target_langs, $source_text, $source_language) = @_;
    $target_langs = ['perl5'] unless defined $target_langs;

    my $weight = $self->get_job_weight($job_script, scalar @$target_langs);
    my $selected_node = $self->select_node($weight);
    my @translation_jobs;

    for my $language (@$target_langs) {
        my $job = {
            job_id         => main::_uuid_v4(),
            source         => "$job_script",
            target_language => $language,
            selected_node  => $selected_node,
        };
        $job->{source_text} = $source_text if defined $source_text;
        $job->{source_language} = $source_language if defined $source_language;
        push @translation_jobs, $job;
    }

    return {
        job              => "$job_script",
        weight           => $weight,
        selected_node    => $selected_node,
        target_langs     => $target_langs,
        translation_jobs => \@translation_jobs,
        status           => defined($selected_node) ? 'selected' : 'unavailable',
    };
}

package main;

sub execute_translation {
    my ($job, $transport) = @_;

    die "no verified node or authorized translation transport"
        unless ref($job) eq 'HASH'
            && defined($job->{selected_node})
            && ref($transport) eq 'CODE';

    my $response = $transport->($job);
    die "invalid transport response" unless ref($response) eq 'HASH';

    for my $key (qw(job_id selected_node target_language)) {
        my $response_value = $response->{$key};
        my $job_value = $job->{$key};
        die "transport response does not match job"
            unless defined($response_value) && defined($job_value)
                && "$response_value" eq "$job_value";
    }

    my $code = $response->{code};
    die "translation did not complete with code"
        unless defined($response->{status})
            && $response->{status} eq 'ok'
            && defined($code)
            && !ref($code)
            && $code =~ /\S/;

    return $code;
}

sub dispatch_abstraction_job {
    my ($job_script, $target_langs) = @_;
    my $dispatcher = JobDispatcher->new();
    return $dispatcher->dispatch($job_script, $target_langs);
}

sub _usage {
    my ($message) = @_;
    print STDERR "$message\n" if defined $message;
    print STDERR "Usage: dispatch_job.pl --job PATH [--langs LANGS] [--weight light|medium|heavy] [--execute]\n";
}

sub main {
    my %args = (
        langs => 'perl5',
    );

    my $ok = GetOptions(
        'job|j=s'    => \$args{job},
        'langs|l=s'  => \$args{langs},
        'weight|w=s' => \$args{weight},
        'execute|x'  => \$args{execute},
    );

    if (!$ok || !defined $args{job}) {
        _usage('A job path is required.') unless !$ok;
        _usage() if !$ok;
        return 2;
    }

    if (defined($args{weight})
        && $args{weight} !~ /\A(?:light|medium|heavy)\z/) {
        _usage("Invalid weight: $args{weight}");
        return 2;
    }

    my $job_path = $args{job};
    unless (-e $job_path) {
        print "❌ Job not found: $job_path\n";
        return 1;
    }

    my $dispatcher = JobDispatcher->new();
    my @target_langs = split /,/, $args{langs}, -1;

    my $weight = defined($args{weight})
        ? $args{weight}
        : $dispatcher->get_job_weight($job_path, scalar @target_langs);

    my $selected_node = $dispatcher->select_node($weight);
    my @stat = stat($job_path);
    die "Cannot stat $job_path: $!" unless @stat;

    print "📦 Job Dispatch Information\n";
    print "=" x 50, "\n";
    print "Job: $job_path\n";
    print "Size: $stat[7] bytes\n";
    print "Target langs: ", join(', ', @target_langs), "\n";
    print "Job weight: $weight\n";
    print "Selected node: ", (defined($selected_node) ? $selected_node : 'None'), "\n";
    print "=" x 50, "\n";

    if ($args{execute}) {
        print STDERR "\nTranslation dispatch on ",
            (defined($selected_node) ? $selected_node : 'None'),
            " is not implemented.\n";
        return 1;
    }

    my $program = $0;
    print "\n💡 To execute: $program --job $args{job} --execute\n";
    return 0;
}

sub gateway_pass_limit {
    my ($node, $available, $current, $busy) = @_;

    return 0 unless exists $NODES{$node};
    return 0 unless ref($available) eq 'HASH'
        && _is_true($available->{$node});

    my $node_ids = $available->{node_ids};
    my $device = ref($node_ids) eq 'HASH' ? $node_ids->{$node} : undef;
    return 0 unless defined($device) && length("$device")
        && defined($current) && "$device" eq "$current";

    return 0 unless defined($busy)
        && !ref($busy)
        && looks_like_number($busy)
        && int($busy) == $busy
        && $busy >= 0;

    my $remaining = 4 - $busy;
    return $remaining > 0 ? $remaining : 0;
}

exit main() unless caller;

1;
