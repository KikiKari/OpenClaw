#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "057a1f7596dfaaf318a37269fae424cda65518f94a85a2f37c2025ba691a3e37", "source_sha256": "4f7c02e40f39e055582e8bf8c5fdbe0a2ca122768754bf98dad962b82951d657", "target_language": "perl5"}
# model_phases.py — portiert nach perl5
# Quelle: python, Manager: model_phases.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use Scalar::Util qw(blessed looks_like_number);
use Time::HiRes qw(time sleep);

our %PHASE_MODELS = (
    external => [
        'openrouter/deepseek/deepseek-v4.1-flash-1017',
        'openrouter/z-ai/glm-5.3',
        'openrouter/qwen/qwen3-coder-next',
        'openai/gpt-6-luna',
    ],
    hybrid => [
        'ollama/gemma4:e4b',
        'ollama/qwen3.5:9b',
        'openai/gpt-6-luna',
        'openrouter/auto-code',
    ],
    local => [
        'ollama/mimo-v2.6:9b',
        'ollama/qwen3.5:9b',
        'ollama/gemma4:e4b',
        'ollama/qwen3.5:4b',
    ],
);

sub _truthy {
    my ($value) = @_;
    return 0 unless defined $value;

    if (ref($value) eq 'HASH') {
        return scalar(keys %{$value}) ? 1 : 0;
    }
    if (ref($value) eq 'ARRAY') {
        return @{$value} ? 1 : 0;
    }

    return $value ? 1 : 0;
}

sub _value {
    my ($hash, $key, $default) = @_;
    return $default unless ref($hash) eq 'HASH' && exists $hash->{$key};
    return defined($hash->{$key}) ? $hash->{$key} : $default;
}

sub models_for_phase {
    my ($phase, $override) = @_;

    die "unknown translation phase\n"
        unless defined($phase) && exists $PHASE_MODELS{$phase};

    return [_truthy($override) ? ($override) : @{$PHASE_MODELS{$phase}}];
}

sub next_phase {
    my ($node_state, $cycle_end, $now) = @_;

    return undef if $now >= $cycle_end;
    return 'external' unless _truthy(_value($node_state, 'external_finished', undef));
    return 'hybrid' unless _truthy(_value($node_state, 'hybrid_finished', undef));
    return 'local';
}

sub finish_phase {
    my ($node_state, $phase) = @_;

    if (defined($phase) && $phase eq 'external') {
        $node_state->{external_finished} = 1;
    } elsif (defined($phase) && $phase eq 'hybrid') {
        die "external phase has not finished\n"
            unless _truthy(_value($node_state, 'external_finished', undef));
        $node_state->{hybrid_finished} = 1;
    } elsif (!defined($phase) || $phase ne 'local') {
        die "unknown translation phase\n";
    }

    return;
}

sub can_retry_failed {
    my ($entry, $phase, $now) = @_;

    return 0 unless ref($entry) eq 'HASH'
        && defined($entry->{status})
        && $entry->{status} eq 'failed';

    my $job = $entry->{job};
    return 0 unless ref($job) eq 'HASH';

    my $old = $job->{model_phase};
    return 1 if defined($old) && defined($phase)
        && (($old eq 'external' && $phase eq 'hybrid')
            || ($old eq 'hybrid' && $phase eq 'local'));

    my $failed_at = $entry->{failed_at};
    my $retryable_capacity =
        defined($entry->{failure_reason})
        && $entry->{failure_reason} eq 'worker_capacity';

    return 0 unless defined($old) && defined($phase)
        && $old eq $phase
        && ($phase eq 'local' || $retryable_capacity)
        && defined($failed_at)
        && looks_like_number($failed_at);

    my $is_boolean = blessed($failed_at)
        && blessed($failed_at) =~ /(?:^|::)Boolean$/;
    return 0 if $is_boolean;

    my $current_time = defined($now) ? $now : time();
    return $current_time - $failed_at >= 300 ? 1 : 0;
}

sub _contains_node {
    my ($nodes, $node) = @_;

    if (ref($nodes) eq 'HASH') {
        return exists $nodes->{$node} ? 1 : 0;
    }
    if (ref($nodes) eq 'ARRAY') {
        for my $candidate (@{$nodes}) {
            return 1 if defined($candidate) && defined($node)
                ? "$candidate" eq "$node"
                : !defined($candidate) && !defined($node);
        }
    }
    return 0;
}

sub run_gateway_cycle {
    my ($state, $nodes, $local_nodes, $run_pass, $save, @options) = @_;

    my %options;
    if (@options == 1 && ref($options[0]) eq 'HASH') {
        %options = %{$options[0]};
    } else {
        die "options must be supplied as key/value pairs\n" if @options % 2;
        %options = @options;
    }

    my $clock = exists($options{clock}) ? $options{clock} : \&time;
    my $sleeper = exists($options{sleep}) ? $options{sleep} : \&sleep;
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
    my $cycle = $state->{modellzyklus};
    if (ref($cycle) ne 'HASH' || $now >= _value($cycle, 'ende', 0)) {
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
        erzeugt      => 0,
        uebersprungen => 0,
        verworfen    => 0,
        dateien      => 0,
    };
    my $unassigned = 0;

    my $add = sub {
        my ($result) = @_;
        for my $key (keys %{$totals}) {
            $totals->{$key} += _value($result, $key, 0);
        }
        $unassigned += _value($result, 'nicht_zugeordnet', 0);
    };

    my $finish = sub {
        my $unresolved = 0;
        my $pending = $state->{$pending_collection};

        if (ref($pending) eq 'HASH') {
            for my $entry (values %{$pending}) {
                next unless ref($entry) eq 'HASH'
                    && ref($entry->{job}) eq 'HASH';

                my $job = $entry->{job};
                next unless defined($job->{model_cycle})
                    && $job->{model_cycle} == $cycle->{start};

                if (!defined($entry->{status})
                    || $entry->{status} ne 'completed'
                    || !_truthy($entry->{accepted})) {
                    $unresolved++;
                }
            }
        }

        my $unfinished_nodes = 0;
        my $status = $cycle->{status};
        for my $node (@{$cycle->{nodes}}) {
            my $node_status = ref($status) eq 'HASH' ? $status->{$node} : undef;
            my $finished = ref($node_status) eq 'HASH'
                && _truthy($node_status->{external_finished})
                && _truthy($node_status->{hybrid_finished});
            $unfinished_nodes++ unless $finished;
        }

        $totals->{verworfen} = $unassigned + $unresolved + $unfinished_nodes;
        return $totals;
    };

    while ($clock->() < $cycle->{ende}) {
        my $started = 0;

        for my $phase ('external', 'hybrid') {
            for my $node (@{$cycle->{nodes}}) {
                return $finish->() if $clock->() >= $cycle->{ende};

                $cycle->{status} ||= {};
                $cycle->{status}{$node} ||= {};
                my $node_state = $cycle->{status}{$node};

                next if _truthy($node_state->{$phase . '_finished'});
                next if $phase eq 'hybrid'
                    && !_truthy($node_state->{external_finished});

                my $result = $run_pass->($node, $phase, $cycle->{ende});
                $started += _value($result, 'gestartet', 0);
                $add->($result);

                return $finish->()
                    if _truthy(_value($result, 'zeitfenster_abgelaufen', 0));

                unless (_truthy(_value($result, 'node_nicht_verfuegbar', 0))) {
                    finish_phase($node_state, $phase);
                    $save->($state);
                }
            }
        }

        my $progress = 0;
        my $failed = 0;

        for my $node (@{$cycle->{nodes}}) {
            last if $clock->() >= $cycle->{ende};

            my $node_status = ref($cycle->{status}) eq 'HASH'
                ? $cycle->{status}{$node}
                : undef;
            next unless ref($node_status) eq 'HASH'
                && _truthy($node_status->{hybrid_finished});

            my $phase = _contains_node($local_nodes, $node) ? 'local' : 'collect';

            if ($phase eq 'collect') {
                my $has_pending = 0;
                my $pending = $state->{$pending_collection};

                if (ref($pending) eq 'HASH') {
                    ENTRY:
                    for my $entry (values %{$pending}) {
                        next unless ref($entry) eq 'HASH';
                        my $job = ref($entry->{job}) eq 'HASH'
                            ? $entry->{job}
                            : {};

                        my $selected_matches =
                            defined($job->{selected_node}) && defined($node)
                            && "$job->{selected_node}" eq "$node";
                        my $cycle_matches =
                            defined($job->{model_cycle})
                            && $job->{model_cycle} == $cycle->{start};
                        my $submitted = defined($entry->{status})
                            && $entry->{status} eq 'submitted';
                        my $unaccepted_completed =
                            defined($entry->{status})
                            && $entry->{status} eq 'completed'
                            && !_truthy($entry->{accepted});

                        if ($selected_matches && $cycle_matches
                            && ($submitted || $unaccepted_completed)) {
                            $has_pending = 1;
                            last ENTRY;
                        }
                    }
                }

                next unless $has_pending;
            }

            my $result = $run_pass->($node, $phase, $cycle->{ende});
            $started += _value($result, 'gestartet', 0);
            $add->($result);
            $progress += _value($result, 'erzeugt', 0);

            $failed ||= _truthy(_value($result, 'verworfen', 0))
                || _truthy(_value($result, 'node_nicht_verfuegbar', 0));

            return $finish->()
                if _truthy(_value($result, 'zeitfenster_abgelaufen', 0));
        }

        if (!$progress) {
            my $remaining = $cycle->{ende} - $clock->();
            $remaining = 0 if $remaining < 0;
            my $delay = $remaining < 30 ? $remaining : 30;
            $sleeper->($delay);
        }
    }

    return $finish->();
}

1;
