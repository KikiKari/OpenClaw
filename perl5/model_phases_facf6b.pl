#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "c162b7e3836b3980707bb85a32b26c1b24018c5b70e26d5b38678fce8a6f82ac", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "perl5"}
# model_phases.py — portiert nach perl5
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

package ModelPhases;

use Exporter qw(import);
use Scalar::Util qw(blessed looks_like_number);
use Time::HiRes qw(time sleep);

our @EXPORT_OK = qw(
    %PHASE_MODELS
    models_for_phase
    next_phase
    finish_phase
    can_retry_failed
    run_gateway_cycle
);

our %PHASE_MODELS = (
    external => [
        'openrouter/deepseek/deepseek-v4.1-flash-1017',
        'openrouter/z-ai/glm-5.3',
        'openrouter/qwen/qwen3-coder-next',
        'openai/gpt-6-luna',
    ],
    hybrid => [
        'ollama/gemma4:12b',
        'ollama/qwen3.5:9b',
        'openai/gpt-6-luna',
        'openrouter/auto-code',
    ],
    local => [
        'ollama/mimo-v2.6:9b',
        'ollama/qwen3.5:9b',
        'ollama/gemma4:12b',
        'ollama/qwen3.5:4b',
        'ollama/gemma4:e4b',
    ],
);

sub _get {
    my ($hash, $key, $default) = @_;
    return $default unless ref($hash) eq 'HASH' && exists $hash->{$key};
    return $hash->{$key};
}

sub _truthy {
    my ($value) = @_;
    return 0 unless defined $value;
    return 1 if ref($value);
    return length($value) ? 1 : 0;
}

sub _contains {
    my ($collection, $needle) = @_;
    if (ref($collection) eq 'HASH') {
        return exists $collection->{$needle};
    }
    if (ref($collection) eq 'ARRAY') {
        for my $item (@{$collection}) {
            return 1 if defined($item) && defined($needle) && "$item" eq "$needle";
            return 1 if !defined($item) && !defined($needle);
        }
    }
    return 0;
}

sub models_for_phase {
    my ($phase, $override) = @_;
    die "unknown translation phase\n" unless exists $PHASE_MODELS{$phase};
    return [_truthy($override) ? ($override) : @{$PHASE_MODELS{$phase}}];
}

sub next_phase {
    my ($node_state, $cycle_end, $now) = @_;
    return undef if $now >= $cycle_end;
    return 'external' unless _truthy(_get($node_state, 'external_finished'));
    return 'hybrid' unless _truthy(_get($node_state, 'hybrid_finished'));
    return 'local';
}

sub finish_phase {
    my ($node_state, $phase) = @_;

    if ($phase eq 'external') {
        $node_state->{external_finished} = 1;
    } elsif ($phase eq 'hybrid') {
        die "external phase has not finished\n"
            unless _truthy(_get($node_state, 'external_finished'));
        $node_state->{hybrid_finished} = 1;
    } elsif ($phase ne 'local') {
        die "unknown translation phase\n";
    }
}

sub can_retry_failed {
    my ($entry, $phase, $now) = @_;
    return 0 unless ref($entry) eq 'HASH'
        && defined(_get($entry, 'status'))
        && _get($entry, 'status') eq 'failed';

    my $job = _get($entry, 'job');
    return 0 unless ref($job) eq 'HASH';

    my $old = _get($job, 'model_phase');
    return 1 if defined($old)
        && (($old eq 'external' && $phase eq 'hybrid')
            || ($old eq 'hybrid' && $phase eq 'local'));

    my $failed_at = _get($entry, 'failed_at');
    my $retryable_capacity = defined(_get($entry, 'failure_reason'))
        && _get($entry, 'failure_reason') eq 'worker_capacity';

    return 0 unless defined($old) && $old eq $phase
        && ($phase eq 'local' || $retryable_capacity);
    return 0 if !defined($failed_at) || ref($failed_at)
        || blessed($failed_at) || !looks_like_number($failed_at);

    my $current_time = defined($now) ? $now : time();
    return $current_time - $failed_at >= 300 ? 1 : 0;
}

sub run_gateway_cycle {
    my ($state, $nodes, $local_nodes, $run_pass, $save, %options) = @_;

    my $clock = exists($options{clock}) ? $options{clock} : sub { time() };
    my $sleeper = exists($options{sleep}) ? $options{sleep} : sub { sleep($_[0]) };
    my $duration = exists($options{duration}) ? $options{duration} : 6 * 60 * 60;
    my $pending_collection = exists($options{pending_collection})
        ? $options{pending_collection}
        : 'auftraege';
    my $priority = $options{priority};
    my $repeat_external = exists($options{repeat_external})
        ? $options{repeat_external}
        : [];

    die "cycle duration must be positive\n" unless $duration > 0;

    my $now = $clock->();
    my $cycle = _get($state, 'modellzyklus');
    if (ref($cycle) ne 'HASH' || $now >= (_get($cycle, 'ende', 0) // 0)) {
        my %seen;
        my @unique_nodes = grep {
            my $key = defined($_) ? "$_" : '';
            !$seen{$key}++
        } @{$nodes};

        $cycle = {
            start  => $now,
            ende   => $now + $duration,
            nodes  => \@unique_nodes,
            status => {},
        };
        $cycle->{prioritaet} = $priority if defined $priority;
        $state->{modellzyklus} = $cycle;
        $save->($state);
    }

    my $totals = {
        erzeugt       => 0,
        uebersprungen => 0,
        verworfen     => 0,
        dateien       => 0,
    };
    my $unassigned = 0;

    my $add = sub {
        my ($result) = @_;
        for my $key (keys %{$totals}) {
            $totals->{$key} += _get($result, $key, 0);
        }
        $unassigned += _get($result, 'nicht_zugeordnet', 0);
    };

    my $finish = sub {
        my $unresolved = 0;
        my $pending = _get($state, $pending_collection, {});
        if (ref($pending) eq 'HASH') {
            for my $entry (values %{$pending}) {
                next unless ref($entry) eq 'HASH'
                    && ref(_get($entry, 'job')) eq 'HASH';

                my $job = $entry->{job};
                next unless defined(_get($job, 'model_cycle'))
                    && $job->{model_cycle} == $cycle->{start};

                if (!defined(_get($entry, 'status'))
                    || $entry->{status} ne 'completed'
                    || !_truthy(_get($entry, 'accepted'))) {
                    $unresolved++;
                }
            }
        }

        my $unfinished_nodes = 0;
        my $status = _get($cycle, 'status', {});
        for my $node (@{$cycle->{nodes}}) {
            my $node_state = ref($status) eq 'HASH'
                ? _get($status, $node, {})
                : {};
            unless (_truthy(_get($node_state, 'external_finished'))
                && _truthy(_get($node_state, 'hybrid_finished'))) {
                $unfinished_nodes++;
            }
        }

        $totals->{verworfen} = $unassigned + $unresolved + $unfinished_nodes;
        return $totals;
    };

    my $idle_rounds = 0;
    while ($clock->() < $cycle->{ende}) {
        my $started = 0;

        for my $phase ('external', 'hybrid') {
            for my $node (@{$cycle->{nodes}}) {
                return $finish->() if $clock->() >= $cycle->{ende};

                my $status = $cycle->{status};
                $status->{$node} = {} unless ref(_get($status, $node)) eq 'HASH';
                my $node_state = $status->{$node};

                next if _truthy(_get($node_state, "${phase}_finished"));
                next if $phase eq 'hybrid'
                    && !_truthy(_get($node_state, 'external_finished'));

                my $result = $run_pass->($node, $phase, $cycle->{ende});
                $started += _get($result, 'gestartet', 0);
                $add->($result);

                return $finish->() if _truthy(_get($result, 'zeitfenster_abgelaufen'));

                unless (_truthy(_get($result, 'node_nicht_verfuegbar'))) {
                    finish_phase($node_state, $phase);
                    $save->($state);
                }
            }
        }

        my $progress = 0;
        my $failed = 0;
        for my $node (@{$cycle->{nodes}}) {
            last if $clock->() >= $cycle->{ende};

            my $status = $cycle->{status};
            my $node_state = ref($status) eq 'HASH'
                ? _get($status, $node, {})
                : {};

            next unless (_contains($local_nodes, $node)
                || _contains($repeat_external, $node))
                && _truthy(_get($node_state, 'hybrid_finished'));

            my $phase = _contains($local_nodes, $node) ? 'local' : 'external';
            my $result = $run_pass->($node, $phase, $cycle->{ende});
            $started += _get($result, 'gestartet', 0);
            $add->($result);
            $progress += _get($result, 'erzeugt', 0);
            $failed ||= _truthy(_get($result, 'verworfen'))
                || _truthy(_get($result, 'node_nicht_verfuegbar'));

            return $finish->() if _truthy(_get($result, 'zeitfenster_abgelaufen'));
        }

        if ($progress) {
            $idle_rounds = 0;
        }

        if (!$progress) {
            $idle_rounds = $started ? 0 : $idle_rounds + 1;
            last if $idle_rounds >= 2;

            if (!$started) {
                my $remaining = $cycle->{ende} - $clock->();
                my $delay = 15 < $remaining ? 15 : $remaining;
                $delay = 0 if $delay < 0;
                $sleeper->($delay);
                next;
            }

            my $remaining = $cycle->{ende} - $clock->();
            last if $remaining <= 0;
            $sleeper->(30 < $remaining ? 30 : $remaining);
        }
    }

    return $finish->();
}

1;
