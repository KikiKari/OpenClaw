#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "0fed44f7b7605bc00a1db1f1e5636bcf5309c591c225d0004b4e460180e480a6", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "perl5"}
# model_phases.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Time::HiRes qw(time sleep);

our %PHASE_MODELS = (
    external => [
        "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
        "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
        "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
        "openrouter/auto",
    ],
    hybrid => [
        "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/nemotron-3-nano:4b", "openrouter/auto",
    ],
    local => [
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
        "ollama/llama3.2:3b",
    ],
);

sub models_for_phase {
    my ($phase, $override) = @_;
    if (!exists $PHASE_MODELS{$phase}) {
        die "unknown translation phase";
    }
    return [$override] if defined $override;
    return [ @{$PHASE_MODELS{$phase}} ];
}

sub next_phase {
    my ($node_state, $cycle_end, $now) = @_;
    $now = time() unless defined $now;
    return undef if $now >= $cycle_end;
    return 'external' unless $node_state->{external_finished};
    return 'hybrid'   unless $node_state->{hybrid_finished};
    return 'local';
}

sub finish_phase {
    my ($node_state, $phase) = @_;
    if ($phase eq 'external') {
        $node_state->{external_finished} = 1;
    } elsif ($phase eq 'hybrid') {
        if (!$node_state->{external_finished}) {
            die "external phase has not finished";
        }
        $node_state->{hybrid_finished} = 1;
    } elsif ($phase ne 'local') {
        die "unknown translation phase";
    }
}

sub can_retry_failed {
    my ($entry, $phase, $now) = @_;
    $now = time() unless defined $now;
    return 0 unless ref($entry) eq 'HASH' && $entry->{status} eq 'failed';
    my $job = $entry->{job};
    return 0 unless ref($job) eq 'HASH';
    my $old = $job->{model_phase};
    return 1 if ($old eq 'external' && $phase eq 'hybrid') ||
                ($old eq 'hybrid'   && $phase eq 'local');
    my $failed_at = $entry->{failed_at};
    my $retryable_capacity = $entry->{failure_reason} eq 'worker_capacity';
    return ($old eq $phase && ($phase eq 'local' || $retryable_capacity) &&
            (ref($failed_at) ne 'HASH' && ref($failed_at) ne 'ARRAY') &&
            $failed_at =~ /^[0-9]+(?:\.[0-9]+)?$/ &&
            $now - $failed_at >= 300) ? 1 : 0;
}

sub run_gateway_cycle {
    my ($state, $nodes, $local_nodes, $run_pass, $save, %args) = @_;
    my $clock     = $args{clock}     // \&time;
    my $sleep     = $args{sleep}     // \&sleep;
    my $duration  = $args{duration}  // (6 * 60 * 60);
    my $pending_collection = $args{pending_collection} // 'auftraege';
    my $priority  = $args{priority};

    if ($duration <= 0) {
        die 'cycle duration must be positive';
    }

    my $now = $clock->();
    my $cycle = $state->{modellzyklus};
    if (!ref($cycle) eq 'HASH' || $now >= ($cycle->{ende} || 0)) {
        $cycle = {
            start  => $now,
            ende   => $now + $duration,
            nodes  => [ do { my %seen; grep { !$seen{$_}++ } @$nodes } ],
            status => {},
        };
        $cycle->{prioritaet} = $priority if defined $priority;
        $state->{modellzyklus} = $cycle;
        $save->($state);
    }

    my %totals = (
        erzeugt         => 0,
        uebersprungen   => 0,
        verworfen       => 0,
        dateien         => 0,
    );
    my $unassigned = 0;

    my $add = sub {
        my $result = shift;
        for my $key (keys %totals) {
            $totals{$key} += $result->{$key} // 0;
        }
        $unassigned += $result->{nicht_zugeordnet} // 0;
    };

    my $finish = sub {
        my $unresolved = 0;
        for my $entry (values %{$state->{$pending_collection} || {}}) {
            next unless ref($entry) eq 'HASH' && ref($entry->{job}) eq 'HASH';
            my $job = $entry->{job};
            next unless $job->{model_cycle} == $cycle->{start};
            next if $entry->{status} eq 'completed' && $entry->{accepted};
            $unresolved++;
        }
        my $unfinished_nodes = 0;
        for my $node (@{$cycle->{nodes}}) {
            my $node_status = $cycle->{status}{$node} || {};
            $unfinished_nodes++ unless $node_status->{external_finished} && $node_status->{hybrid_finished};
        }
        $totals{verworfen} = $unassigned + $unresolved + $unfinished_nodes;
        return \%totals;
    };

    while ($clock->() < $cycle->{ende}) {
        for my $phase (qw(external hybrid)) {
            for my $node (@{$cycle->{nodes}}) {
                last if $clock->() >= $cycle->{ende};
                my $node_state = ($cycle->{status}{$node} ||= {});
                next if $node_state->{$phase . '_finished'};
                next if $phase eq 'hybrid' && !$node_state->{external_finished};

                my $result = $run_pass->($node, $phase, $cycle->{ende});
                $add->($result);
                if ($result->{zeitfenster_abgelaufen}) {
                    return $finish->();
                }
                if (!$result->{node_nicht_verfuegbar} && ($result->{gestartet} // 1) > 0) {
                    finish_phase($node_state, $phase);
                    $save->($state);
                }
            }
        }

        my $progress = 0;
        my $failed = 0;
        for my $node (@{$cycle->{nodes}}) {
            last if $clock->() >= $cycle->{ende};
            next unless grep { $_ eq $node } @$local_nodes;
            next unless ($cycle->{status}{$node} || {})->{hybrid_finished};

            my $result = $run_pass->($node, 'local', $cycle->{ende});
            $add->($result);
            $progress += $result->{erzeugt} // 0;
            $failed ||= ($result->{verworfen} || $result->{node_nicht_verfuegbar}) ? 1 : 0;
            if ($result->{zeitfenster_abgelaufen}) {
                return $finish->();
            }
        }

        last if !$progress;

        my $pending = 0;
        for my $entry (values %{$state->{$pending_collection} || {}}) {
            next unless ref($entry) eq 'HASH' && $entry->{status} eq 'failed';
            next unless ref($entry->{job}) eq 'HASH';
            my $phase = $entry->{job}{model_phase};
            next unless $phase eq 'external' || $phase eq 'hybrid' || $phase eq 'local';
            my $failed_at = $entry->{failed_at};
            next unless defined $failed_at && $failed_at =~ /^[0-9]+(?:\.[0-9]+)?$/;
            next unless $failed_at >= $cycle->{start};
            $pending = 1;
            last;
        }

        last unless $failed || $pending;

        my $remaining = $cycle->{ende} - $clock->();
        last if $remaining <= 0;
        $sleep->(min(300, $remaining));
    }

    return $finish->();
}

sub min {
    my ($a, $b) = @_;
    return $a < $b ? $a : $b;
}
