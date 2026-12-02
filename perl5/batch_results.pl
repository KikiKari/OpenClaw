#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "5ab9264c266442c3074b2b66ce3a34fb4d429235524b823efb92d51ba6e7bbc2", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "perl5"}
# batch_results.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Digest::SHA qw(sha256_hex);
use JSON qw(decode_json encode_json);

# Versioned, run-bound result envelopes for the Projects runner.

sub _canonical {
    my ($value) = @_;
    my $json = JSON->new->utf8->canonical->encode($value);
    return $json;
}

sub build {
    my ($manifest, $records) = @_;
    
    # validate_jobs($manifest->{jobs}, $manifest->{count});
    
    if (@$records != @{$manifest->{jobs}}) {
        die "batch result count mismatch";
    }
    
    my @outputs = ();
    for my $i (0 .. $#{$manifest->{jobs}}) {
        my $request = $manifest->{jobs}[$i];
        my $record = $records->[$i];
        
        if (ref($record) ne 'HASH' || !defined($record->{status}) || ($record->{status} ne 'completed' && $record->{status} ne 'failed')) {
            die "batch has unresolved jobs";
        }
        
        if (!defined($record->{released}) || $record->{released} ne 'true') {
            die "batch has unconfirmed releases";
        }
        
        my $job = $record->{job} || {};
        
        if (($job->{job_id}//'') ne $request->{job_id} ||
            ($job->{source_sha256}//'') ne $request->{source_sha256} ||
            ($job->{source_language}//'') ne $request->{source_language} ||
            ($job->{target_language}//'') ne $request->{target_language}) {
            die "result does not match request";
        }
        
        my %entry = (
            job_id => $request->{job_id},
            source_sha256 => $request->{source_sha256},
            target_language => $request->{target_language},
            status => $record->{status}
        );
        
        if ($record->{status} eq 'completed') {
            my $result = $record->{result} || {};
            my $code = $result->{code};
            
            if (($result->{status}//'') ne 'ok' || !defined($code) || ref($code) || !length($code =~ s/^\s+|\s+$//gr) ||
                ($result->{job_id}//'') ne ($job->{job_id}//'') ||
                ($result->{target_language}//'') ne ($job->{target_language}//'') ||
                ($result->{selected_node}//'') ne ($job->{selected_node}//'')) {
                die "invalid node result";
            }
            
            $entry{code} = $code;
            $entry{code_sha256} = sha256_hex(encode_utf8($code));
            $entry{selected_node} = $job->{selected_node};
            $entry{attempt_id} = $job->{attempt_id};
        }
        
        push @outputs, \%entry;
    }
    
    my %value = (
        version => 1,
        run_id => $manifest->{run_id},
        run_attempt => $manifest->{run_attempt},
        workflow_sha => $manifest->{workflow_sha},
        results => \@outputs
    );
    
    return _canonical(\%value);
}

sub verify {
    my ($data, $manifest) = @_;
    
    if (!defined($data) || length($data) > 100 * 1024 * 1024) {
        die "invalid result envelope size";
    }
    
    # validate_jobs($manifest->{jobs}, $manifest->{count});
    
    my $value = decode_json($data);
    
    if (ref($value) ne 'HASH' || 
        join(',', sort keys %$value) ne 'results,run_attempt,run_id,version,workflow_sha' ||
        !exists $value->{version} || !exists $value->{run_id} || !exists $value->{run_attempt} || 
        !exists $value->{workflow_sha} || !exists $value->{results}) {
        die "invalid result envelope";
    }
    
    if ($value->{version} != 1 ||
        $value->{run_id} ne $manifest->{run_id} ||
        $value->{run_attempt} != $manifest->{run_attempt} ||
        $value->{workflow_sha} ne $manifest->{workflow_sha}) {
        die "result run mismatch";
    }
    
    my $results = $value->{results};
    if (ref($results) ne 'ARRAY' || @$results != @{$manifest->{jobs}}) {
        die "result count mismatch";
    }
    
    for my $i (0 .. $#{$manifest->{jobs}}) {
        my $expected = $manifest->{jobs}[$i];
        my $actual = $results->[$i];
        
        if (ref($actual) ne 'HASH' ||
            ($actual->{job_id}//'') ne $expected->{job_id} ||
            ($actual->{source_sha256}//'') ne $expected->{source_sha256} ||
            ($actual->{target_language}//'') ne $expected->{target_language}) {
            die "result identity mismatch";
        }
        
        if (($actual->{status}//'') eq 'failed') {
            my @keys = sort keys %$actual;
            if (join(',', @keys) ne 'job_id,source_sha256,status,target_language') {
                die "invalid failed result";
            }
        } elsif (($actual->{status}//'') eq 'completed') {
            my @required_keys = qw(job_id source_sha256 target_language status code code_sha256 selected_node attempt_id);
            my @actual_keys = sort keys %$actual;
            if (join(',', @actual_keys) ne join(',', sort @required_keys)) {
                die "invalid completed result";
            }
            
            my $code = $actual->{code};
            if (!defined($code) || ref($code) || !length($code =~ s/^\s+|\s+$//gr) ||
                sha256_hex(encode_utf8($code)) ne $actual->{code_sha256} ||
                !defined($actual->{selected_node}) || ref($actual->{selected_node}) || !length($actual->{selected_node}) ||
                !defined($actual->{attempt_id}) || ref($actual->{attempt_id}) || !length($actual->{attempt_id})) {
                die "invalid result content";
            }
        } else {
            die "nonterminal result";
        }
    }
    
    return $value;
}

sub encode_utf8 {
    my ($str) = @_;
    utf8::encode($str);
    return $str;
}

1;
