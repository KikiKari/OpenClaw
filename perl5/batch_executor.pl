#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "e7365f5bf1ac7eae3a71bf731ebf25b1992fa512a235c20febdd07fae6eb3b02", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "perl5"}
# batch_executor.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Digest::SHA qw(sha256_hex);
use DBI;

# Execute and resume one persisted translation attempt over the Gateway.

require 'batch_state.pl';
require 'dependabot_monitor.pl';

# Load LANGUAGES from github_actions_inbox equivalent
my %LANGUAGES = (
    # This would need to be populated with actual language values
    # from the Perl equivalent of github_actions_inbox
);

sub release_terminal {
    my ($run_id, $run_attempt, $record, $transport) = @_;
    
    # Release only after saving the outcome; retry cleanup without resubmitting.
    if (($record->{status} ne "completed" && $record->{status} ne "failed") || $record->{released}) {
        return $record;
    }
    
    my $job = $record->{job};
    my $response;
    eval {
        $response = $transport->_request($job->{selected_node}, {
            operation => "release",
            job_id => $job->{job_id},
            attempt_id => $job->{attempt_id}
        }, $job->{selected_device_id});
    };
    if ($@) {
        return $record;
    }
    
    if (ref($response) eq 'HASH' && 
        $response->{status} eq "released" &&
        $response->{job_id} eq $job->{job_id} &&
        $response->{attempt_id} eq $job->{attempt_id} &&
        $response->{selected_node} eq $job->{selected_node} &&
        $response->{target_language} eq $job->{target_language}) {
        
        batch_state::record_release($run_id, $run_attempt, $job->{job_id}, $job->{attempt_id});
        return batch_state::get_job($run_id, $run_attempt, $job->{job_id});
    }
    return $record;
}

sub execute_or_resume {
    my ($run_id, $run_attempt, $job, $transport) = @_;
    
    # Submit once; after an uncertain result query the same node and attempt.
    #
    # A caller must first fetch the commit-pinned source, apply secret/content and
    # CSS checks, and choose a connected node with the required storage reserve.
    # The result is stored on the gateway; publishing it remains the caller's job.
    
    my @required = ("job_id", "attempt_id", "selected_node", "selected_device_id",
                   "target_language", "source_text", "source_sha256");
                   
    if (ref($job) ne 'HASH') {
        die "incomplete translation job";
    }
    
    for my $k (@required) {
        if (!defined $job->{$k} || ref($job->{$k}) || !$job->{$k}) {
            die "incomplete translation job";
        }
    }
    
    if (!exists $LANGUAGES{$job->{target_language}}) {
        die "unsupported target language";
    }
    
    if (defined $job->{source_contract_version} && $job->{source_contract_version} == 2) {
        require 'source_contract.pl';
        source_contract::verify($job);
    } elsif (sha256_hex($job->{source_text}) ne $job->{source_sha256}) {
        die "source hash mismatch";
    }
    
    batch_state::register_job($run_id, $run_attempt, $job);
    my $claimed = batch_state::claim_job($run_id, $run_attempt, $job->{job_id});
    my $current = batch_state::get_job($run_id, $run_attempt, $job->{job_id});
    
    if ($current->{status} eq "completed" || $current->{status} eq "failed") {
        return release_terminal($run_id, $run_attempt, $current, $transport);
    }
    
    my $original = $current->{job};
    my $operation;
    
    if (defined $claimed) {
        $operation = { operation => "execute", job => $original };
    } else {
        $operation = { 
            operation => "status", 
            job_id => $original->{job_id}, 
            attempt_id => $original->{attempt_id} 
        };
    }
    
    my $response;
    eval {
        $response = $transport->_request($original->{selected_node}, $operation, $original->{selected_device_id});
    };
    if ($@) {
        # The execute request may already have reached the node. Never resend.
        if ($current->{status} ne "unknown") {
            batch_state::record_outcome($run_id, $run_attempt, $job->{job_id}, $original->{attempt_id}, "unknown");
        }
        return batch_state::get_job($run_id, $run_attempt, $job->{job_id});
    }
    
    if (ref($response) ne 'HASH') {
        if ($current->{status} ne "unknown") {
            batch_state::record_outcome($run_id, $run_attempt, $job->{job_id}, $original->{attempt_id}, "unknown");
        }
        return batch_state::get_job($run_id, $run_attempt, $job->{job_id});
    }
    
    for my $k ("job_id", "attempt_id", "selected_node", "target_language") {
        if ($response->{$k} ne $original->{$k}) {
            if ($current->{status} ne "unknown") {
                batch_state::record_outcome($run_id, $run_attempt, $job->{job_id}, $original->{attempt_id}, "unknown");
            }
            return batch_state::get_job($run_id, $run_attempt, $job->{job_id});
        }
    }
    
    if (($response->{status} eq "completed" || $response->{status} eq "failed") &&
        (!defined $response->{reason} || substr($response->{reason}, 0, 20) ne "source_correction_")) {
        
        my $contract = $response->{diagnostic_contract};
        if (defined $contract && $contract ne "provider-errors-v2") {
            my $state = (defined $contract && $contract ne "") ? 
                       "worker_installed_diagnostics_mismatch" : 
                       "worker_loaded_diagnostics_unverified";
                       
            eval {
                dependabot_monitor::health("gateway_worker_diagnostics", "$run_id/$run_attempt/$job->{job_id}", $state);
            };
            # Ignore exceptions: OSError, ValueError, TypeError, sqlite3.Error
        }
    }
    
    if ($response->{status} eq "completed") {
        batch_state::record_outcome($run_id, $run_attempt, $job->{job_id}, $original->{attempt_id},
                                   "completed", $response->{response});
    } elsif ($response->{status} eq "failed" || $response->{status} eq "unknown") {
        my %allowed = map { $_ => 1 } (
            "provider_multiple_failures", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
            "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
            "provider_timeout", "provider_transport", "provider_invalid_response", "provider_http_error",
            'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish', 'provider_empty_content',
            "worker_failed", "worker_input_or_system", "worker_invalid_response", "worker_spawn_error",
            "worker_response_too_large", "worker_exit_nonzero", "worker_invalid_job", "worker_node_mismatch",
            "worker_credential_missing", "worker_invalid_settings", "provider_usage_limit",
            "worker_installed_diagnostics_mismatch", "worker_loaded_diagnostics_unverified",
            "source_correction_unsupported", "source_correction_source_hash_mismatch",
            "source_correction_corrected_hash_mismatch", "source_correction_rejected"
        );
        
        my $reason = exists $allowed{$response->{reason}} ? $response->{reason} : "worker_unclassified";
        eval {
            dependabot_monitor::health("gateway_worker", "$run_id/$run_attempt/$job->{job_id}", $reason);
        };
        # Ignore exceptions
        
        batch_state::record_outcome($run_id, $run_attempt, $job->{job_id}, $original->{attempt_id}, $response->{status});
    }
    
    $current = batch_state::get_job($run_id, $run_attempt, $job->{job_id});
    return release_terminal($run_id, $run_attempt, $current, $transport);
}

1;
