#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "d5ed02ec88e494d8ae66ee13d8c327d0b865e9bf902bcaecde01cea359bb1ad4", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "perl6"}
# model_phases.py — portiert nach perl6
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

class X::ValueError is Exception {
    has Str $.details is required;

    method message() {
        $!details
    }
}

sub wall-clock() {
    now.to-posix
}

sub default-sleep($seconds) {
    sleep $seconds
}

sub is-dict($value) {
    $value ~~ Associative
}

sub hget($hash, $key, $default = Nil) {
    if is-dict($hash) && ($hash{$key}:exists) {
        return $hash{$key};
    }
    $default
}

sub py-truthy($value) {
    return False unless $value.defined;
    return so $value if $value ~~ Bool;
    return $value != 0 if $value ~~ Numeric;
    return $value.chars > 0 if $value ~~ Str;
    return $value.elems > 0 if $value ~~ Positional || $value ~~ Associative;
    so $value
}

our %PHASE_MODELS =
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
    ];

sub models_for_phase($phase, $override = Nil) {
    unless %PHASE_MODELS{$phase}:exists {
        die X::ValueError.new(details => 'unknown translation phase');
    }

    return [$override] if py-truthy($override);
    %PHASE_MODELS{$phase}.clone
}

sub next_phase($node_state, $cycle_end, $now) {
    return Nil if $now >= $cycle_end;
    return 'external' unless py-truthy(hget($node_state, 'external_finished'));
    return 'hybrid' unless py-truthy(hget($node_state, 'hybrid_finished'));
    'local'
}

sub finish_phase($node_state, $phase) {
    if $phase eq 'external' {
        $node_state{'external_finished'} = True;
    }
    elsif $phase eq 'hybrid' {
        unless py-truthy(hget($node_state, 'external_finished')) {
            die X::ValueError.new(details => 'external phase has not finished');
        }
        $node_state{'hybrid_finished'} = True;
    }
    elsif $phase ne 'local' {
        die X::ValueError.new(details => 'unknown translation phase');
    }
}

sub can_retry_failed($entry, $phase, $now = Nil) {
    return False unless is-dict($entry);
    return False unless hget($entry, 'status') eq 'failed';

    my $job = hget($entry, 'job');
    return False unless is-dict($job);

    my $old = hget($job, 'model_phase');
    return True if ($old eq 'external' && $phase eq 'hybrid')
                || ($old eq 'hybrid' && $phase eq 'local');

    my $failed_at = hget($entry, 'failed_at');
    my $retryable_capacity = hget($entry, 'failure_reason') eq 'worker_capacity';

    return False unless $old eq $phase
        && ($phase eq 'local' || $retryable_capacity)
        && $failed_at ~~ Numeric
        && $failed_at !~~ Bool;

    my $current_time = $now.defined ?? $now !! wall-clock();
    $current_time - $failed_at >= 300
}

sub run_gateway_cycle(
    $state,
    $nodes,
    $local_nodes,
    $run_pass,
    $save,
    :$clock = &wall-clock,
    :$sleep = &default-sleep,
    :$duration = 6 * 60 * 60,
    :$pending_collection = 'auftraege',
    :$priority = Nil,
    :$repeat_external = [],
) {
    if $duration <= 0 {
        die X::ValueError.new(details => 'cycle duration must be positive');
    }

    my $now = $clock();
    my $cycle = hget($state, 'modellzyklus');

    if !is-dict($cycle) || $now >= hget($cycle, 'ende', 0) {
        my @cycle_nodes;
        my %seen;

        for $nodes.list -> $node {
            unless %seen{$node}:exists {
                %seen{$node} = True;
                @cycle_nodes.push($node);
            }
        }

        $cycle = {
            start  => $now,
            ende   => $now + $duration,
            nodes  => @cycle_nodes.Array,
            status => {},
        };

        $cycle{'prioritaet'} = $priority if $priority.defined;
        $state{'modellzyklus'} = $cycle;
        $save($state);
    }

    my $totals = {
        erzeugt        => 0,
        uebersprungen  => 0,
        verworfen      => 0,
        dateien        => 0,
    };
    my $unassigned = 0;

    my $add = -> $result {
        for $totals.keys -> $key {
            $totals{$key} += hget($result, $key, 0);
        }
        $unassigned += hget($result, 'nicht_zugeordnet', 0);
    };

    my $finish = -> {
        my $unresolved = 0;
        my $pending = hget($state, $pending_collection, {});

        if is-dict($pending) {
            for $pending.values -> $entry {
                next unless is-dict($entry);
                my $job = hget($entry, 'job');
                next unless is-dict($job);
                next unless hget($job, 'model_cycle') eq $cycle{'start'};

                if hget($entry, 'status') ne 'completed'
                    || !py-truthy(hget($entry, 'accepted')) {
                    $unresolved++;
                }
            }
        }

        my $unfinished_nodes = 0;
        my $status = $cycle{'status'};

        for $cycle{'nodes'}.list -> $node {
            my $node_state = hget($status, $node, {});
            my $finished = py-truthy(hget($node_state, 'external_finished'))
                && py-truthy(hget($node_state, 'hybrid_finished'));
            $unfinished_nodes++ unless $finished;
        }

        $totals{'verworfen'} = $unassigned + $unresolved + $unfinished_nodes;
        $totals
    };

    my $idle_rounds = 0;

    while $clock() < $cycle{'ende'} {
        my $started = 0;

        for <external hybrid> -> $phase {
            for $cycle{'nodes'}.list -> $node {
                return $finish() if $clock() >= $cycle{'ende'};

                my $status = $cycle{'status'};
                my $node_state = $status{$node} //= {};

                next if py-truthy(hget($node_state, $phase ~ '_finished'));
                next if $phase eq 'hybrid'
                    && !py-truthy(hget($node_state, 'external_finished'));

                my $result = $run_pass($node, $phase, $cycle{'ende'});
                $started += hget($result, 'gestartet', 0);
                $add($result);

                return $finish() if py-truthy(hget($result, 'zeitfenster_abgelaufen'));

                unless py-truthy(hget($result, 'node_nicht_verfuegbar')) {
                    finish_phase($node_state, $phase);
                    $save($state);
                }
            }
        }

        my $progress = 0;
        my $failed = False;

        for $cycle{'nodes'}.list -> $node {
            last if $clock() >= $cycle{'ende'};

            my $is_local = so $local_nodes.list.grep({ $_ eq $node });
            my $is_repeat_external = so $repeat_external.list.grep({ $_ eq $node });
            my $status = $cycle{'status'};
            my $node_state = hget($status, $node, {});

            next unless ($is_local || $is_repeat_external)
                && py-truthy(hget($node_state, 'hybrid_finished'));

            my $phase = $is_local ?? 'local' !! 'external';
            my $result = $run_pass($node, $phase, $cycle{'ende'});
            $started += hget($result, 'gestartet', 0);
            $add($result);
            $progress += hget($result, 'erzeugt', 0);
            $failed = $failed
                || py-truthy(hget($result, 'verworfen'))
                || py-truthy(hget($result, 'node_nicht_verfuegbar'));

            return $finish() if py-truthy(hget($result, 'zeitfenster_abgelaufen'));
        }

        if $progress {
            $idle_rounds = 0;
        }

        unless $progress {
            # Ignore historical failures. Allow one further pass for late results.
            $idle_rounds = $started ?? 0 !! $idle_rounds + 1;

            last if $idle_rounds >= 2;

            unless $started {
                my $remaining = $cycle{'ende'} - $clock();
                $remaining = 0 if $remaining < 0;
                $remaining = 15 if $remaining > 15;
                $sleep($remaining);
                next;
            }

            my $remaining = $cycle{'ende'} - $clock();
            last if $remaining <= 0;
            $remaining = 30 if $remaining > 30;
            $sleep($remaining);
        }
    }

    $finish()
}
