#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "731afb882faf2aa8d1ed2185f0db228bc42eaf71701af03c4233be155b13100d", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "perl6"}
# model_phases.py — portiert nach perl6
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use v6;

# Configured translation model chains for each execution phase.

my %PHASE_MODELS =
    external => (
        "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
        "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
        "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
        "openrouter/auto",
    ),
    hybrid => (
        "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/nemotron-3-nano:4b", "openrouter/auto",
    ),
    local => (
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
        "ollama/llama3.2:3b",
    );

sub models-for-phase($phase, $override = Nil) {
    unless %PHASE_MODELS{$phase}:exists {
        die "unknown translation phase";
    }
    return $override ?? [$override] !! [%PHASE_MODELS{$phase}.list];
}

sub next-phase(%node-state, $cycle-end, $now) {
    # Return the next eligible phase for a node within a single cycle.
    #
    # The caller persists node_state and only records a phase after its pass has
    # finished. Unknown in-flight attempts are reconciled by the transport, not
    # by this scheduler.
    
    return Nil if $now >= $cycle-end;
    return "external" unless %node-state<external_finished>;
    return "hybrid" unless %node-state<hybrid_finished>;
    return "local";
}

sub finish-phase(%node-state, $phase) {
    # Mark an external or hybrid pass complete, including terminal failure.
    
    if $phase eq "external" {
        %node-state<external_finished> = True;
    } elsif $phase eq "hybrid" {
        die "external phase has not finished" unless %node-state<external_finished>;
        %node-state<hybrid_finished> = True;
    } elsif $phase ne "local" {
        die "unknown translation phase";
    }
}

sub can-retry-failed($entry, $phase, $now = Nil) {
    return False unless $entry ~~ Hash && $entry<status> eq 'failed';
    my $job = $entry<job>;
    return False unless $job ~~ Hash;
    my $old = $job<model_phase>;
    
    if ($old, $phase) ∈ (('external', 'hybrid'), ('hybrid', 'local')) {
        return True;
    }
    
    my $failed-at = $entry<failed_at>;
    # Capacity rejection occurs before worker execution; retry after cooldown.
    my $retryable-capacity = $entry<failure_reason> eq 'worker_capacity';
    
    return ($old eq $phase && ($phase eq 'local' || $retryable-capacity)
            && $failed-at ~~ Numeric && !$failed-at ~~ Bool
            && ($now.defined ?? $now !! now) - $failed-at >= 300);
}

sub run-gateway-cycle(%state, @nodes, @local-nodes, &run-pass, &save,
                     :&clock = { now }, :&sleep = { sleep $^a }, :$duration = 6 * 60 * 60,
                     :$pending-collection = 'auftraege', :$priority = Nil) {
    # Run resumable per-node passes, then local passes within the cycle.
    #
    # A pass callback returns counters plus optional ``node_nicht_verfuegbar``
    # and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
    # identities remain owned by the manager/transport, not this scheduler.
    
    die 'cycle duration must be positive' if $duration <= 0;
    my $now = clock();
    my $cycle = %state<modellzyklus>;
    
    if !$cycle ~~ Hash || $now >= ($cycle<ende> // 0) {
        $cycle = {
            start => $now,
            ende => $now + $duration,
            nodes => @nodes.unique.list,
            status => {},
        };
        $cycle<prioritaet> = $priority if $priority.defined;
        %state<modellzyklus> = $cycle;
        save(%state);
    }
    
    my %totals = erzeugt => 0, uebersprungen => 0, verworfen => 0, dateien => 0;
    my $unassigned = 0;
    
    sub add(%result) {
        for %totals.keys -> $key {
            %totals{$key} += %result{$key} // 0;
        }
        $unassigned += %result<nicht_zugeordnet> // 0;
    }
    
    sub finish() {
        my $unresolved = 0;
        for %state{$pending-collection}.values -> $entry {
            next unless $entry ~~ Hash && $entry<job> ~~ Hash;
            my $job = $entry<job>;
            next unless $job<model_cycle> == $cycle<start>;
            next if $entry<status> eq 'completed' && $entry<accepted>;
            $unresolved++;
        }
        
        my $unfinished-nodes = $cycle<nodes>.grep({
            not all($cycle<status>{$_}.grep(*.defined).map({
                .<external_finished> && .<hybrid_finished>
            }))
        }).elems;
        
        %totals<verworfen> = $unassigned + $unresolved + $unfinished-nodes;
        return %totals;
    }
    
    while clock() < $cycle<ende> {
        for <external hybrid> -> $phase {
            for $cycle<nodes>.list -> $node {
                return finish() if clock() >= $cycle<ende>;
                my %node-state := $cycle<status>{$node} //= {};
                next if %node-state{"{$phase}_finished"};
                next if $phase eq 'hybrid' && !%node-state<external_finished>;
                
                my %result = run-pass($node, $phase, $cycle<ende>);
                add(%result);
                
                return finish() if %result<zeitfenster_abgelaufen>;
                
                if !%result<node_nicht_verfuegbar> && (%result<gestartet> // 1) > 0 {
                    finish-phase(%node-state, $phase);
                    save(%state);
                }
            }
        }
        
        my $progress = 0;
        my $failed = False;
        
        for $cycle<nodes>.list -> $node {
            last if clock() >= $cycle<ende>;
            next unless $node ∈ @local-nodes && $cycle<status>{$node}<hybrid_finished>;
            
            my %result = run-pass($node, 'local', $cycle<ende>);
            add(%result);
            $progress += %result<erzeugt> // 0;
            $failed = $failed || ?(%result<verworfen> || %result<node_nicht_verfuegbar>);
            
            return finish() if %result<zeitfenster_abgelaufen>;
        }
        
        unless $progress {
            my $pending = False;
            for %state{$pending-collection}.values -> $entry {
                if $entry ~~ Hash && $entry<status> eq 'failed'
                   && $entry<job> ~~ Hash
                   && $entry<job><model_phase> ∈ <external hybrid local>
                   && $entry<failed_at> ~~ Numeric
                   && $entry<failed_at> >= $cycle<start> {
                    $pending = True;
                    last;
                }
            }
            
            # A missing node is retained as unfinished, but must not hold the
            # manager lock for hours when no runnable work remains.
            unless $failed || $pending {
                last;
            }
            
            my $remaining = $cycle<ende> - clock();
            last if $remaining <= 0;
            sleep(min(300, $remaining));
        }
    }
    
    return finish();
}
