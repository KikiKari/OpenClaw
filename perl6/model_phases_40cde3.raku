#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "2160d4ff622a15cb3e7f372be1d0958335281023288aa54fccfc15963883bfb2", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "perl6"}
# model_phases.py — portiert nach perl6
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

class X::ValueError is Exception { }

our constant PHASE_MODELS = {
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
};

sub getv($hash, $key, $default = Nil) {
    return $hash{$key} if $hash.exists($key);
    return $default;
}

sub pytruth($value) {
    return False unless $value.defined;
    return so $value if $value ~~ Bool;
    return $value != 0 if $value ~~ Numeric;
    return $value.chars > 0 if $value ~~ Str;
    return $value.elems > 0 if $value ~~ Positional;
    return $value.elems > 0 if $value ~~ Associative;
    return True;
}

sub is-python-number($value) {
    return $value.defined && $value ~~ Numeric && !($value ~~ Bool);
}

sub models_for_phase($phase, $override = Nil) {
    unless PHASE_MODELS{$phase}:exists {
        die X::ValueError.new(:message('unknown translation phase'));
    }
    return [$override] if pytruth($override);
    return [|PHASE_MODELS{$phase}];
}

sub next_phase($node_state, $cycle_end, $now) {
    # Return the next eligible phase for a node within a single cycle.
    #
    # The caller persists node_state and only records a phase after its pass has
    # finished. Unknown in-flight attempts are reconciled by the transport, not
    # by this scheduler.
    return Nil if $now >= $cycle_end;
    return 'external' unless pytruth(getv($node_state, 'external_finished'));
    return 'hybrid' unless pytruth(getv($node_state, 'hybrid_finished'));
    return 'local';
}

sub finish_phase($node_state, $phase) {
    # Mark an external or hybrid pass complete, including terminal failure.
    if $phase eq 'external' {
        $node_state<external_finished> = True;
    }
    elsif $phase eq 'hybrid' {
        unless pytruth(getv($node_state, 'external_finished')) {
            die X::ValueError.new(:message('external phase has not finished'));
        }
        $node_state<hybrid_finished> = True;
    }
    elsif $phase ne 'local' {
        die X::ValueError.new(:message('unknown translation phase'));
    }
}

sub can_retry_failed($entry, $phase, $now = Nil) {
    return False unless $entry ~~ Hash && getv($entry, 'status') eq 'failed';

    my $job = getv($entry, 'job');
    return False unless $job ~~ Hash;

    my $old = getv($job, 'model_phase');
    return True if ($old eq 'external' && $phase eq 'hybrid')
        || ($old eq 'hybrid' && $phase eq 'local');

    my $failed_at = getv($entry, 'failed_at');
    my $retryable_capacity = getv($entry, 'failure_reason') eq 'worker_capacity';

    return False unless $old eq $phase
        && ($phase eq 'local' || $retryable_capacity)
        && is-python-number($failed_at);

    my $current_time = $now.defined ?? $now !! DateTime.now.posix;
    return $current_time - $failed_at >= 300;
}

sub run_gateway_cycle(
    $state,
    $nodes,
    $local_nodes,
    $run_pass,
    $save,
    :$clock = -> { DateTime.now.posix },
    :$sleep = -> $seconds { sleep $seconds },
    :$duration = 6 * 60 * 60,
    :$pending_collection = 'auftraege',
    :$priority = Nil,
    :$repeat_external = [],
) {
    # Run resumable per-node passes, then local passes within the cycle.
    #
    # A pass callback returns counters plus optional node_nicht_verfuegbar
    # and zeitfenster_abgelaufen flags. Completed translations and attempt
    # identities remain owned by the manager/transport, not this scheduler.
    if $duration <= 0 {
        die X::ValueError.new(:message('cycle duration must be positive'));
    }

    my $now = $clock();
    my $cycle = getv($state, 'modellzyklus');

    if $cycle !~~ Hash || $now >= getv($cycle, 'ende', 0) {
        my @cycle_nodes;
        for $nodes.list -> $node {
            @cycle_nodes.push($node)
                unless @cycle_nodes.first({ $_ eq $node }).defined;
        }

        $cycle = {
            start  => $now,
            ende   => $now + $duration,
            nodes  => [@cycle_nodes],
            status => {},
        };
        $cycle<prioritaet> = $priority if $priority.defined;
        $state<modellzyklus> = $cycle;
        $save($state);
    }

    my $totals = {
        erzeugt       => 0,
        uebersprungen => 0,
        verworfen     => 0,
        dateien       => 0,
    };
    my $unassigned = 0;

    my $add = -> $result {
        for <erzeugt uebersprungen verworfen dateien> -> $key {
            $totals{$key} += getv($result, $key, 0);
        }
        $unassigned += getv($result, 'nicht_zugeordnet', 0);
    };

    my $finish = -> {
        my $unresolved = 0;
        my $pending = getv($state, $pending_collection, {});

        for $pending.values -> $entry {
            next unless $entry ~~ Hash;
            my $job = getv($entry, 'job');
            next unless $job ~~ Hash;
            next unless getv($job, 'model_cycle') eq $cycle<start>;
            if (getv($entry, 'status') ne 'completed' || !pytruth(getv($entry, 'accepted'))) {
                $unresolved++;
            }
        }

        my $unfinished_nodes = 0;
        for $cycle<nodes>.list -> $node {
            my $node_state = getv($cycle<status>, $node, {});
            unless pytruth(getv($node_state, 'external_finished'))
                && pytruth(getv($node_state, 'hybrid_finished')) {
                $unfinished_nodes++;
            }
        }

        $totals<verworfen> = $unassigned + $unresolved + $unfinished_nodes;
        return $totals;
    };

    while $clock() < $cycle<ende> {
        for <external hybrid> -> $phase {
            for $cycle<nodes>.list -> $node {
                return $finish() if $clock() >= $cycle<ende>;

                my $node_state = $cycle<status>{$node} //= {};
                next if pytruth(getv($node_state, $phase ~ '_finished'));
                next if $phase eq 'hybrid' && !pytruth(getv($node_state, 'external_finished'));

                my $result = $run_pass($node, $phase, $cycle<ende>);
                $add($result);
                return $finish() if pytruth(getv($result, 'zeitfenster_abgelaufen'));

                if (!pytruth(getv($result, 'node_nicht_verfuegbar'))
                    && getv($result, 'gestartet', 1) > 0) {
                    finish_phase($node_state, $phase);
                    $save($state);
                }
            }
        }

        my $progress = 0;
        my $failed = False;

        for $cycle<nodes>.list -> $node {
            last if $clock() >= $cycle<ende>;

            my $is_local = so $local_nodes.list.grep({ $_ eq $node });
            my $is_repeat_external = so $repeat_external.list.grep({ $_ eq $node });
            my $node_state = getv($cycle<status>, $node, {});

            next unless ($is_local || $is_repeat_external)
                && pytruth(getv($node_state, 'hybrid_finished'));

            my $phase = $is_local ?? 'local' !! 'external';
            my $result = $run_pass($node, $phase, $cycle<ende>);
            $add($result);
            $progress += getv($result, 'erzeugt', 0);
            $failed = $failed || pytruth(getv($result, 'verworfen'))
                || pytruth(getv($result, 'node_nicht_verfuegbar'));

            return $finish() if pytruth(getv($result, 'zeitfenster_abgelaufen'));
        }

        if !$progress {
            my $pending = False;
            my $entries = getv($state, $pending_collection, {});

            for $entries.values -> $entry {
                next unless $entry ~~ Hash
                    && getv($entry, 'status') eq 'failed';

                my $job = getv($entry, 'job');
                next unless $job ~~ Hash;

                my $model_phase = getv($job, 'model_phase');
                next unless $model_phase eq 'external'
                    || $model_phase eq 'hybrid'
                    || $model_phase eq 'local';

                my $failed_at = getv($entry, 'failed_at');
                next unless is-python-number($failed_at)
                    && $failed_at >= $cycle<start>;

                $pending = True;
                last;
            }

            # A missing node is retained as unfinished, but must not hold the
            # manager lock for hours when no runnable work remains.
            if !($failed || $pending) {
                last;
            }

            my $remaining = $cycle<ende> - $clock();
            last if $remaining <= 0;
            $sleep($remaining < 300 ?? $remaining !! 300);
        }
    }

    return $finish();
}
