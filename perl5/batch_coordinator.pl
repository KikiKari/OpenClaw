#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "5a0da542d279bedc7d676963ad86bbeb16caa78317bc794e82c104f7033933fa", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "perl5"}
# batch_coordinator.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Time::HiRes qw(time);
use threads;
use Thread::Queue;
use threads::shared;

# Resume a validated Actions batch without changing node identity on retry.
require batch_executor;
require batch_preparer;
require batch_state;
require dependabot_monitor;
require observation_queue;
require github_actions_inbox;

my %_last_rebalance :shared;

sub rebalance_pending {
    my ($run_id, $attempt, $records, $transport, $blocked) = @_;
    my $now = time();
    my $key = "$run_id:$attempt";
    {
        lock(%_last_rebalance);
        if (exists $_last_rebalance{$key} && $now - $_last_rebalance{$key} < 60) {
            return;
        }
        $_last_rebalance{$key} = $now;
    }

    my @pending = grep { $_->{'status'} eq 'pending' } values %$records;
    return unless @pending;

    eval {
        my $availability = $transport->available();
        my $node_ids = $availability->{'node_ids'} || {};
        my $manager = batch_preparer::load_manager();
        my $free = $manager->node_speicherstatus();

        my @supported = grep {
            !grep { $_ eq $blocked } @$blocked
            && $availability->{$_} eq 'true'
            && defined $node_ids->{$_}
            && ref($node_ids->{$_}) eq ''
            && length($node_ids->{$_})
            && $manager->node_hat_reserve($_, $node_ids->{$_}, $free)
        } qw(node1 node2 node3 node4 node5 node6);

        unless (@supported) {
            dependabot_monitor::health('gateway_batch', "$run_id/$attempt", 'node_pending_no_eligible_target');
            return;
        }

        my %counts = map {
            my $node = $_;
            $node => scalar grep { ($_->{'job'}{'selected_node'} || '') eq $node } @pending
        } @supported;

        my %source_counts;
        for my $record (values %$records) {
            my $job = $record->{'job'} || {};
            my $sha = $job->{'source_sha256'};
            $source_counts{$sha}++ if defined $sha;
        }

        for my $record (@pending) {
            my $job = $record->{'job'};
            my $old = $job->{'selected_node'};
            my $text = $job->{'source_text'};
            next unless defined $text && length($text);

            my $weight = length(encode_utf8($text)) * ($source_counts{$job->{'source_sha256'}} || 1);
            my @choices = qw(node1 node2 node3 node4 node5 node6);
            my @eligible = grep {
                grep { $_ eq $_ } @supported
                && (!defined $job->{'source_contract_version'} || $job->{'source_contract_version'} != 2 || $_ =~ /^(node[2346])$/)
            } @choices;

            next unless @eligible;

            my $target = (sort { $counts{$a} <=> $counts{$b} } @eligible)[0];
            my $current_valid = defined $old
                && grep { $_ eq $old } @eligible
                && defined $job->{'selected_device_id'}
                && defined $node_ids->{$old}
                && $job->{'selected_device_id'} eq $node_ids->{$old};

            next if $current_valid && ($target eq $old || $counts{$old} <= $counts{$target} + 1);

            my $moved = batch_state::reassign_pending($run_id, $attempt, $job->{'job_id'}, $target, $node_ids->{$target});
            if ($moved) {
                $counts{$old}-- if defined $old && exists $counts{$old};
                $counts{$target}++;
                $record->{'job'} = $moved;
            }
        }
    };
    if ($@) {
        dependabot_monitor::health('gateway_batch', "$run_id/$attempt", 'node_pending_rebalance_unavailable');
        return;
    }
}

sub encode_utf8 {
    my ($str) = @_;
    # Very basic UTF-8 encoding for ASCII subset
    $str =~ s/([\x80-\xFF])/sprintf("&#%d;", ord($1))/ge;
    return $str;
}

sub process {
    my ($manifest, $token, $transport) = @_;

    github_actions_inbox::validate_jobs($manifest->{"jobs"}, $manifest->{"count"});
    batch_state::register_batch($manifest);

    my $run_id = $manifest->{"run_id"};
    my $attempt = $manifest->{"run_attempt"};

    my %existing;
    my @new_items;

    for my $item (@{$manifest->{"jobs"}}) {
        my $record = batch_state::get_job($run_id, $attempt, $item->{"job_id"});
        if (!defined $record) {
            push @new_items, $item;
        } else {
            my $original = $record->{"job"};
            if (defined $original->{"excluded_reason"}
                && grep { $_ eq $original->{"excluded_reason"} }
                   qw(source_contains_credentials source_too_large source_invalid_utf8 source_target_ineligible source_empty)) {
                dependabot_monitor::health("gateway_worker", "$run_id/$attempt/$item->{'job_id'}", $original->{"excluded_reason"});
            }
            for my $key (qw(source_sha256 source_language target_language)) {
                if (defined $original->{$key} && defined $item->{$key}) {
                    die "persisted job does not match request" if $original->{$key} ne $item->{$key};
                } elsif (defined $original->{$key} || defined $item->{$key}) {
                    die "persisted job does not match request";
                }
            }
            $existing{$item->{"job_id"}} = $original;
        }
    }

    if (@new_items) {
        my %new_manifest = %$manifest;
        $new_manifest{"jobs"} = \@new_items;
        for my $job (batch_preparer::prepare(\%new_manifest, $token, $transport)) {
            if (defined $job->{"excluded_reason"}
                && grep { $_ eq $job->{"excluded_reason"} }
                   qw(source_contains_credentials source_too_large source_invalid_utf8 source_target_ineligible source_empty)) {
                batch_state::register_excluded($run_id, $attempt, $job);
                dependabot_monitor::health("gateway_worker", "$run_id/$attempt/$job->{'job_id'}", $job->{"excluded_reason"});
            } else {
                batch_state::register_job($run_id, $attempt, $job);
            }
            $existing{$job->{"job_id"}} = $job;
        }
    }

    my %records = map {
        my $item = $_;
        $item->{"job_id"} => batch_state::get_job($run_id, $attempt, $item->{"job_id"})
    } @{$manifest->{"jobs"}};

    my $db = observation_queue::connect();
    eval {
        $db->begin_work;
        dependabot_monitor::init($db);
        my $sth_failures = $db->prepare("SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE ?");
        $sth_failures->execute("$run_id/$attempt/%");
        my $failures = $sth_failures->fetchall_arrayref({});

        my $sth_credit = $db->prepare("SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'");
        $sth_credit->execute();
        my $credit = $sth_credit->fetchrow_hashref;

        my @blocked;
        my %billing_latest;

        for my $row (@$failures) {
            my $scope = $row->{scope};
            my $reason = $row->{state};
            my $updated_at = $row->{updated_at};
            my $jid = (split '/', $scope)[-1];
            next unless exists $records{$jid} && $records{$jid}{'status'} eq 'failed';
            my $node = $records{$jid}{'job'}{'selected_node'};
            if ($reason eq 'provider_authentication' || $reason eq 'provider_permission') {
                push @blocked, $node;
            } elsif ($reason eq 'provider_billing') {
                $billing_latest{$node} = $updated_at if !exists $billing_latest{$node} || $updated_at > $billing_latest{$node};
            }
        }

        my $now = int(time());
        my $credit_fresh = $credit && $credit->{state} eq 'ok' && $now - $credit->{updated_at} <= 900 && $now >= $credit->{updated_at};

        my %recovering = map { $_ => 1 }
            grep { $credit_fresh && $credit->{updated_at} > $billing_latest{$_} }
            keys %billing_latest;

        @blocked = (@blocked, grep { !exists $recovering{$_} } keys %billing_latest);

        if (%recovering) {
            eval {
                my $recovery_availability = $transport->available();
                my $recovery_ids = $recovery_availability->{'node_ids'} || {};
                my $manager = batch_preparer::load_manager();
                my $recovery_space = $manager->node_speicherstatus();

                for my $node (keys %recovering) {
                    my $device = $recovery_ids->{$node};
                    if (!$recovery_availability->{$node}
                        || !defined $device
                        || ref($device)
                        || !length($device)
                        || (grep {
                                $_->{'status'} eq 'pending'
                                && $_->{'job'}{'selected_node'} eq $node
                                && $_->{'job'}{'selected_device_id'} ne $device
                            } values %records)
                        || !$manager->node_hat_reserve($node, $device, $recovery_space)) {
                        push @blocked, $node;
                    }
                }
            };
            if ($@) {
                push @blocked, keys %recovering;
            }
        }

        if (@blocked) {
            eval {
                my $availability = $transport->available();
                my $node_ids = $availability->{'node_ids'} || {};
                my $manager = batch_preparer::load_manager();
                my $free = $manager->node_speicherstatus();

                my @candidates = grep {
                    !grep { $_ eq $_ } @blocked
                    && $availability->{$_}
                    && defined $node_ids->{$_}
                    && ref($node_ids->{$_}) eq ''
                    && length($node_ids->{$_})
                    && $manager->node_hat_reserve($_, $node_ids->{$_}, $free)
                } qw(node1 node2 node3 node4 node5 node6);

                my %load = map {
                    my $node = $_;
                    $node => scalar grep {
                        $_->{'status'} eq 'pending'
                        && $_->{'job'}{'selected_node'} eq $node
                    } values %records
                } @candidates;

                if (!@candidates
                    && grep {
                        $_->{'status'} eq 'pending'
                        && grep { $_ eq $_->{'job'}{'selected_node'} } @blocked
                    } values %records) {
                    dependabot_monitor::health('gateway_batch', "$run_id/$attempt", 'node_pending_no_eligible_target');
                }

                for my $item (@{$manifest->{'jobs'}}) {
                    my $jid = $item->{'job_id'};
                    my $record = $records{$jid};
                    next unless $record->{'status'} eq 'pending'
                        && grep { $_ eq $record->{'job'}{'selected_node'} } @blocked;

                    my @supported = grep {
                        !defined $record->{'job'}{'source_contract_version'}
                        || $record->{'job'}{'source_contract_version'} != 2
                        || $_ =~ /^(node[2346])$/
                    } @candidates;

                    next unless @supported;

                    my $node = (sort { $load{$a} <=> $load{$b} } @supported)[0];
                    my $changed = batch_state::reassign_pending($run_id, $attempt, $jid, $node, $node_ids->{$node});
                    if ($changed) {
                        $existing{$jid} = $changed;
                        $records{$jid} = { %{$records{$jid}}, job => $changed };
                        $load{$node}++;
                    }
                }
            };
        }

        rebalance_pending($run_id, $attempt, \%records, $transport, \@blocked);

        for my $jid (keys %records) {
            if ($records{$jid}{'status'} eq 'pending') {
                $existing{$jid} = $records{$jid}{'job'};
            }
        }

        my %groups;
        for my $item (@{$manifest->{'jobs'}}) {
            my $jid = $item->{'job_id'};
            next unless $records{$jid}{'status'} eq 'pending'
                || ($records{$jid}{'status'} =~ /^(completed|failed)$/
                    && !$records{$jid}{'released'});
            my $node = $records{$jid}{'job'}{'selected_node'};
            push @{$groups{$node}}, $jid;
        }

        my $queue = Thread::Queue->new();
        for my $ids (values %groups) {
            $queue->enqueue($ids);
        }
        $queue->end();

        my $worker_count = $queue->pending ? (6 < $queue->pending ? 6 : $queue->pending) : 0;
        my @threads;
        for (1..$worker_count) {
            push @threads, threads->create(sub {
                while (defined(my $ids = $queue->dequeue_nb)) {
                    my @result;
                    for my $jid (@$ids) {
                        push @result, [$jid, batch_executor::execute_or_resume($run_id, $attempt, $existing{$jid}, $transport)];
                    }
                    threads->yield();
                    return \@result;
                }
            });
        }

        for my $thr (@threads) {
            if (my $result = $thr->join) {
                for my $pair (@$result) {
                    my ($jid, $record) = @$pair;
                    $records{$jid} = $record;
                }
            }
        }

        my %busy = map { $_ => 1 }
            (map { $records{$_}{'job'}{'selected_node'} }
                grep { $records{$_}{'status'} =~ /^(submitted|unknown)$/
                    || ($records{$_}{'status'} =~ /^(completed|failed)$/ && !$records{$_}{'released'}) }
                keys %records),
            @blocked;

        my @candidates;
        for my $item (@{$manifest->{'jobs'}}) {
            my $jid = $item->{'job_id'};
            next unless $records{$jid}{'status'} eq 'pending';
            my $node = $records{$jid}{'job'}{'selected_node'};
            next if $busy{$node};
            $busy{$node} = 1;
            push @candidates, $jid;
        }

        if (@candidates) {
            my $submit_queue = Thread::Queue->new();
            $submit_queue->enqueue($_) for @candidates;
            $submit_queue->end();

            my @submit_threads;
            my $submit_worker_count = @candidates < 6 ? @candidates : 6;
            for (1..$submit_worker_count) {
                push @submit_threads, threads->create(sub {
                    my @results;
                    while (defined(my $jid = $submit_queue->dequeue_nb)) {
                        push @results, [$jid, batch_executor::execute_or_resume($run_id, $attempt, $existing{$jid}, $transport)];
                        threads->yield();
                    }
                    return \@results;
                });
            }

            for my $thr (@submit_threads) {
                if (my $result = $thr->join) {
                    for my $pair (@$result) {
                        my ($jid, $record) = @$pair;
                        $records{$jid} = $record;
                    }
                }
            }
        }

        $db->commit;
    };
    if ($@) {
        eval { $db->rollback };
        warn $@;
    }
    $db->disconnect;

    return [map { $records{$_->{'job_id'}} } @{$manifest->{'jobs'}}];
}
