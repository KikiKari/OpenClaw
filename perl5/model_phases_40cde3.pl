#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "f6f610ea3a53a905e82f24fab344b071339a58a3a3267e0680d20c6d33fc69d9", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "perl5"}
# model_phases.py — portiert nach perl5
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

package ModelPhases;

use Exporter qw(import);
use Scalar::Util qw(blessed looks_like_number);
use Time::HiRes qw(time sleep);

our @EXPORT = qw(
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

sub _dict_key {
    my ($value) = @_;
    return "\0UNDEF" unless defined $value;
    return "$value";
}

sub _get {
    my ($hash, $key, $default) = @_;
    return $default unless ref($hash) eq 'HASH' && exists $hash->{$key};
    return $hash->{$key};
}

sub _py_truth {
    my ($value) = @_;
    return 0 unless defined $value;
    if (blessed($value)) {
        return "$value" eq '0' ? 0 : 1;
    }
    return 1 if ref($value);
    return length("$value") ? 1 : 0;
}

sub _is_number_non_bool {
    my ($value) = @_;
    return 0 unless defined $value && !ref($value);
    return 0 if blessed($value);
    return looks_like_number($value) ? 1 : 0;
}

sub models_for_phase {
    my ($phase, $override) = @_;

    die "unknown translation phase\n" unless exists $PHASE_MODELS{$phase};
    return [_py_truth($override) ? ($override) : @{$PHASE_MODELS{$phase}}];
}

sub next_phase {
    my ($node_state, $cycle_end, $now) = @_;

    return undef if $now >= $cycle_end;
    return 'external' unless _py_truth(_get($node_state, 'external_finished', undef));
    return 'hybrid' unless _py_truth(_get($node_state, 'hybrid_finished', undef));
    return 'local';
}

sub finish_phase {
    my ($node_state, $phase) = @_;

    if ($phase eq 'external') {
        $node_state->{external_finished} = 1;
    } elsif ($phase eq 'hybrid') {
        die "external phase has not finished\n"
            unless _py_truth(_get($node_state, 'external_finished', undef));
        $node_state->{hybrid_finished} = 1;
    } elsif ($phase ne 'local') {
        die "unknown translation phase\n";
    }
}

sub can_retry_failed {
    my ($entry, $phase, $now) = @_;

    return 0 unless ref($entry) eq 'HASH'
        && defined _get($entry, 'status', undef)
        && _get($entry, 'status', undef) eq 'failed';

    my $job = _get($entry, 'job', undef);
    return 0 unless ref($job) eq 'HASH';

    my $old = _get($job, 'model_phase', undef);
    return 1 if (defined($old) && $old eq 'external' && $phase eq 'hybrid')
        || (defined($old) && $old eq 'hybrid' && $phase eq 'local');

    my $failed_at = _get($entry, 'failed_at', undef);
    my $retryable_capacity =
        (defined _get($entry, 'failure_reason', undef)
            && _get($entry, 'failure_reason', undef) eq 'worker_capacity');

    return 0 unless defined($old) && $old eq $phase
        && ($phase eq 'local' || $retryable_capacity)
        && _is_number_non_bool($failed_at);

    my $current_time = defined($now) ? $now : time();
    return $current_time - $failed_at >= 300 ? 1 : 0;
}

sub run_gateway_cycle {
    my ($state, $nodes, $local_nodes, $run_pass, $save, %options) = @_;

    my $clock = $options{clock} // sub { time() };
    my $sleep_callback = $options{sleep} // sub { sleep($_[0]) };
    my $duration = exists $options{duration} ? $options{duration} : 6 * 60 * 60;
    my $pending_collection = exists $options{pending_collection}
        ? $options{pending_collection}
        : 'auftraege';
    my $priority = $options{priority};
    my $repeat_external = $options{repeat_external} // [];

    die "cycle duration must be positive\n" unless $duration > 0;

    my $now = $clock->();
    my $cycle = _get($state, 'modellzyklus', undef);

    if (ref($cycle) ne 'HASH' || $now >= _get($cycle, 'ende', 0)) {
        my %seen;
        my @unique_nodes;
        for my $node (@{$nodes}) {
            my $key = _dict_key($node);
            next if $seen{$key}++;
            push @unique_nodes, $node;
        }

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
                    && ref(_get($entry, 'job', undef)) eq 'HASH';

                my $job = $entry->{job};
                next unless defined _get($job, 'model_cycle', undef)
                    && $job->{model_cycle} == $cycle->{start};

                if (!defined(_get($entry, 'status', undef))
                    || $entry->{status} ne 'completed'
                    || !_py_truth(_get($entry, 'accepted', undef))) {
                    $unresolved++;
                }
            }
        }

        my $unfinished_nodes = 0;
        for my $node (@{$cycle->{nodes}}) {
            my $node_state = _get($cycle->{status}, _dict_key($node), {});
            my $complete = 1;
            for my $phase ('external', 'hybrid') {
                $complete = 0
                    unless _py_truth(_get($node_state, $phase . '_finished', undef));
            }
            $unfinished_nodes++ unless $complete;
        }

        $totals->{verworfen} = $unassigned + $unresolved + $unfinished_nodes;
        return $totals;
    };

    while ($clock->() < $cycle->{ende}) {
        for my $phase ('external', 'hybrid') {
            for my $node (@{$cycle->{nodes}}) {
                return $finish->() if $clock->() >= $cycle->{ende};

                my $node_key = _dict_key($node);
                my $node_state = $cycle->{status}{$node_key} //= {};

                next if _py_truth(_get($node_state, $phase . '_finished', undef));
                next if $phase eq 'hybrid'
                    && !_py_truth(_get($node_state, 'external_finished', undef));

                my $result = $run_pass->($node, $phase, $cycle->{ende});
                $add->($result);

                return $finish->()
                    if _py_truth(_get($result, 'zeitfenster_abgelaufen', undef));

                if (!_py_truth(_get($result, 'node_nicht_verfuegbar', undef))
                    && _get($result, 'gestartet', 1) > 0) {
                    finish_phase($node_state, $phase);
                    $save->($state);
                }
            }
        }

        my $progress = 0;
        my $failed = 0;

        my %local_set = map { _dict_key($_) => 1 } @{$local_nodes};
        my %repeat_set = map { _dict_key($_) => 1 } @{$repeat_external};

        for my $node (@{$cycle->{nodes}}) {
            last if $clock->() >= $cycle->{ende};

            my $node_key = _dict_key($node);
            my $is_local = $local_set{$node_key};
            my $is_repeat = $repeat_set{$node_key};
            my $node_state = _get($cycle->{status}, $node_key, {});

            next unless ($is_local || $is_repeat)
                && _py_truth(_get($node_state, 'hybrid_finished', undef));

            my $phase = $is_local ? 'local' : 'external';
            my $result = $run_pass->($node, $phase, $cycle->{ende});
            $add->($result);
            $progress += _get($result, 'erzeugt', 0);
            $failed ||= _py_truth(_get($result, 'verworfen', undef))
                || _py_truth(_get($result, 'node_nicht_verfuegbar', undef));

            return $finish->()
                if _py_truth(_get($result, 'zeitfenster_abgelaufen', undef));
        }

        if (!$progress) {
            my $pending_work = 0;
            my $pending = _get($state, $pending_collection, {});

            if (ref($pending) eq 'HASH') {
                for my $entry (values %{$pending}) {
                    next unless ref($entry) eq 'HASH'
                        && defined(_get($entry, 'status', undef))
                        && $entry->{status} eq 'failed'
                        && ref(_get($entry, 'job', undef)) eq 'HASH';

                    my $phase = _get($entry->{job}, 'model_phase', undef);
                    next unless defined($phase)
                        && ($phase eq 'external' || $phase eq 'hybrid' || $phase eq 'local');

                    my $failed_at = _get($entry, 'failed_at', undef);
                    next unless _is_number_non_bool($failed_at)
                        && $failed_at >= $cycle->{start};

                    $pending_work = 1;
                    last;
                }
            }

            # A missing node stays unfinished, but must not hold the manager
            # lock for hours when no runnable work remains.
            if (!$failed && !$pending_work) {
                last;
            }

            my $remaining = $cycle->{ende} - $clock->();
            last if $remaining <= 0;
            $sleep_callback->($remaining < 300 ? $remaining : 300);
        }
    }

    return $finish->();
}

1;
