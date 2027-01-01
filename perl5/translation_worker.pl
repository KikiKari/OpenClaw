#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "2428803e0cfce0ea10dfbaf8aa52b241f83ce2d6bfde35017f05cd619348e569", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "perl5"}
# translation_worker.py — portiert nach perl5
# Quelle: python, Manager: translation_worker.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Getopt::Long qw(GetOptions);
use JSON qw(decode_json encode_json);
use LWP::UserAgent;
use HTTP::Request;
use Time::HiRes qw(sleep);

# Konstanten
my $API_URL = "https://openrouter.ai/api/v1/chat/completions";
my @MODELS = (
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
);
my $ATTEMPTS = 3;
my $MODEL_TIMEOUT = 240;
my $MAX_REQUEST_BYTES = 1048576;  # 1 MiB
my $MAX_RESPONSE_BYTES = 1048576;  # 1 MiB

# IDENTITY und INPUTS sind Felder, die aus dem Job übernommen werden
my @IDENTITY = qw(id source_name target_description source_language);
my @INPUTS = qw(source_text system_prompt selected_node);

sub translate {
    my ($job, $node, $api_key) = @_;
    
    # Validierung des Jobs
    if (ref($job) ne 'HASH') {
        die "invalid job";
    }
    for my $k (@IDENTITY, @INPUTS) {
        if (!exists $job->{$k} || !defined $job->{$k} || ref($job->{$k}) ne '' || $job->{$k} !~ /\S/) {
            die "invalid job";
        }
    }
    if ($job->{selected_node} ne $node) {
        die "job does not match configured node";
    }
    if (!defined $api_key || $api_key !~ /\S/) {
        die "OPENROUTER_API_KEY is missing";
    }
    my $hint = $job->{markup_hint} // "";
    if (ref($hint) ne '' || !defined $hint) {
        die "invalid markup hint";
    }
    
    my $prompt = "Portiere die folgende Datei $job->{source_name} von $job->{source_language} nach $job->{target_description}.\n";
    if ($hint) {
        $prompt .= "$hint\n";
    }
    $prompt .= "\n----- Beginn $job->{source_name} -----\n$job->{source_text}\n----- Ende $job->{source_name} -----";
    
    my ($models, $attempts, $model_timeout);
    my $settings = $job->{model_settings};
    if (!defined $settings) {
        my $override = $ENV{ABSTRACTIONS_MODELL};
        $models = defined $override ? [$override] : \@MODELS;
        $attempts = $ATTEMPTS;
        $model_timeout = $MODEL_TIMEOUT;
    } else {
        if (ref($settings) ne 'HASH') {
            die "invalid model settings";
        }
        $models = $settings->{models};
        $attempts = $settings->{attempts};
        $model_timeout = $settings->{timeout_seconds};
        
        if (ref($models) ne 'ARRAY' || !@$models || @$models > 10 ||
            grep { ref($_) ne '' || !defined $_ || $_ !~ /\S/ } @$models ||
            !defined $attempts || ref($attempts) ne '' || $attempts !~ /^\d+$/ || $attempts < 1 || $attempts > 3 ||
            !defined $model_timeout || ref($model_timeout) ne '' || $model_timeout !~ /^\d+$/ || $model_timeout < 1 || $model_timeout > $MODEL_TIMEOUT) {
            die "invalid model settings";
        }
    }
    
    my $ua = LWP::UserAgent->new;
    $ua->timeout($model_timeout);
    
    for my $model (@$models) {
        for my $attempt (1 .. $attempts) {
            my $payload = {
                model => $model,
                messages => [
                    { role => "system", content => $job->{system_prompt} },
                    { role => "user", content => $prompt }
                ],
                temperature => 0.1,
                max_tokens => 8000
            };
            
            my $json_data = encode_json($payload);
            my $req = HTTP::Request->new('POST' => $API_URL);
            $req->header('Authorization' => "Bearer $api_key");
            $req->header('Content-Type' => 'application/json');
            $req->header('HTTP-Referer' => 'https://github.com/KikiKari/Projects');
            $req->header('X-Title' => 'Abstractions Manager');
            $req->content($json_data);
            
            eval {
                my $res = $ua->request($req);
                if (!$res->is_success) {
                    my $status = $res->code;
                    if ($status ~~ [400, 401, 402, 404]) {
                        die "break_outer";
                    }
                    die "retry";
                }
                
                my $raw = $res->decoded_content;
                if (length($raw) > $MAX_RESPONSE_BYTES) {
                    die "model response exceeds limit";
                }
                
                my $data = decode_json($raw);
                my $choice = $data->{choices}[0];
                my $code = $choice->{message}{content};
                if ($choice->{finish_reason} ne "stop" || !defined $code || ref($code) ne '' || $code !~ /\S/) {
                    die "model response incomplete";
                }
                
                my %result;
                for my $key (@IDENTITY) {
                    $result{$key} = $job->{$key};
                }
                $result{status} = "ok";
                $result{code} = $code;
                return \%result;
            };
            
            if ($@) {
                if ($@ eq "break_outer\n") {
                    last;
                }
                # retry bei anderen Fehlern
            }
            
            my $delay = 2 ** $attempt;
            $delay = 20 if $delay > 20;
            sleep($delay);
        }
    }
    
    die "no model returned a complete response";
}

sub main {
    my $node;
    GetOptions('node=s' => \$node) or die "Falsche Optionen";
    if (!defined $node) {
        die "--node ist erforderlich";
    }
    
    eval {
        # Lies die Eingabe
        my $input;
        {
            local $/;
            $input = <STDIN>;
        }
        if (length($input) > $MAX_REQUEST_BYTES) {
            die "request exceeds limit";
        }
        
        my $job = decode_json($input);
        my $api_key = $ENV{OPENROUTER_API_KEY} // "";
        my $response = translate($job, $node, $api_key);
        my $encoded = encode_json($response);
        utf8::encode($encoded);  # Stelle sicher, dass UTF-8 korrekt kodiert wird
        if (length($encoded) > $MAX_RESPONSE_BYTES) {
            die "response exceeds limit";
        }
        print "$encoded\n";
        return 0;
    };
    
    if ($@) {
        print STDERR "translation worker failed\n";
        return 1;
    }
    
    return 0;
}

exit(main()) unless caller;
