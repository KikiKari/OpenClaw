#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "29c888856b14c0891481ff24d1f3ccab4258c612720713c3af25446007262388", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "perl5"}
# translation_worker.py — portiert nach perl5
# Quelle: python, Manager: translation_worker.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Getopt::Long qw(GetOptions);
use JSON qw(decode_json encode_json);
use LWP::UserAgent;
use HTTP::Request;
use File::Spec;
use File::Path qw(make_path);
use Time::HiRes qw(sleep);

# Experimental JSON/stdin translation worker; not the historical runner.
#
# The launcher must execute this process on the authorized node. --node is an
# operator configuration check, not cryptographic proof of execution location.

my $API_URL = "https://openrouter.ai/api/v1/chat/completions";
my @MODELS = (
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
);
my $ATTEMPTS = 3;
my $MODEL_TIMEOUT = 240;

my $MAX_REQUEST_BYTES = 1048576;
my $MAX_RESPONSE_BYTES = 1048576;

my @IDENTITY = qw(id source_name target_description);
my @INPUTS = qw(source_language source_text system_prompt selected_node);

package TranslationFailure {
    use parent qw(Exception::Class::Base);
    sub new {
        my ($class, $category) = @_;
        my $self = $class->SUPER::new($category);
        $self->{category} = $category;
        return $self;
    }
    sub category { $_[0]->{category} }
}

sub translate {
    my ($job, $node, $api_key) = @_;
    my $opener = shift || sub {
        my ($request, $timeout) = @_;
        my $ua = LWP::UserAgent->new;
        $ua->timeout($timeout // $MODEL_TIMEOUT);
        return $ua->request($request);
    };
    my $sleep = shift || sub { sleep($_[0]); };

    # Validate job structure
    unless (ref($job) eq 'HASH') {
        die TranslationFailure->new("worker_invalid_job");
    }
    for my $k (@IDENTITY, @INPUTS) {
        unless (defined $job->{$k} && !ref($job->{$k}) && $job->{$k} =~ /\S/) {
            die TranslationFailure->new("worker_invalid_job");
        }
    }
    unless ($job->{selected_node} eq $node) {
        die TranslationFailure->new("worker_node_mismatch");
    }
    my $hint = $job->{markup_hint} // "";
    unless (!ref($hint)) {
        die TranslationFailure->new("worker_invalid_job");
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
        @$models = $override ? [$override] : \@MODELS;
        $attempts = $ATTEMPTS;
        $model_timeout = $MODEL_TIMEOUT;
    } else {
        unless (ref($settings) eq 'HASH') {
            die TranslationFailure->new("worker_invalid_settings");
        }
        $models = $settings->{models};
        $attempts = $settings->{attempts};
        $model_timeout = $settings->{timeout_seconds};

        unless (ref($models) eq 'ARRAY' && @$models && @$models <= 16 &&
                all { defined $_ && !ref($_) && /\S/ } @$models &&
                defined $attempts && $attempts =~ /^\d+$/ && 1 <= $attempts && $attempts <= 3 &&
                defined $model_timeout && $model_timeout =~ /^\d+$/ && 1 <= $model_timeout && $model_timeout <= $MODEL_TIMEOUT) {
            die TranslationFailure->new("worker_invalid_settings");
        }
    }

    my %failures;
    for my $model (@$models) {
        my ($url, $provider_model, $credential, $provider) = resolve_model($model, $api_key);
        if (($provider eq "openai" || $provider eq "openrouter") && !$credential) {
            $failures{provider_authentication} = 1;
            next;
        }

        for my $attempt (1 .. $attempts) {
            my $payload = {
                model => $provider_model,
                messages => [
                    { role => "system", content => $job->{system_prompt} },
                    { role => "user", content => $prompt }
                ],
                temperature => 0.1,
                max_tokens => 8000
            };
            my $headers = { "Content-Type" => "application/json" };
            if ($credential && ($provider eq "openai" || $provider eq "openrouter")) {
                $headers->{"Authorization"} = "Bearer $credential";
            }
            if ($provider eq "openrouter") {
                $headers->{"HTTP-Referer"} = "https://github.com/KikiKari/Projects";
                $headers->{"X-Title"} = "Abstractions Manager";
            }

            my $json_payload = encode_json($payload);
            my $request = HTTP::Request->new(POST => $url, [%$headers], $json_payload);

            eval {
                my $result = $opener->($request, $model_timeout);
                my $raw = $result->decoded_content;
                if (length($raw) > $MAX_RESPONSE_BYTES) {
                    die TranslationFailure->new("provider_response_too_large");
                }

                my $document;
                eval { $document = decode_json($raw); };
                if ($@) {
                    die TranslationFailure->new("provider_invalid_json");
                }

                my $choice;
                eval {
                    $choice = $document->{choices}[0];
                    my $code = $choice->{message}{content};
                    my $finish = $choice->{finish_reason};
                    unless ($finish eq "stop") {
                        die TranslationFailure->new("provider_incomplete_finish");
                    }
                    unless (defined $code && $code =~ /\S/) {
                        die TranslationFailure->new("provider_empty_content");
                    }
                    my %response = map { $_ => $job->{$_} } @IDENTITY;
                    $response{status} = "ok";
                    $response{code} = $code;
                    die { success => 1, response => \%response };
                };
                if ($@) {
                    die TranslationFailure->new("provider_missing_fields");
                }
            };
            if ($@) {
                if (ref($@) eq 'HASH' && $@->{success}) {
                    return $@->{response};
                } elsif ($@->isa('TranslationFailure')) {
                    $failures{$@->category} = 1;
                } elsif ($@->isa('LWP::UserAgent::ProtocolException')) {
                    if ($@ =~ /usage limit exceeded/i) {
                        $failures{provider_usage_limit} = 1;
                    }
                    my $status = $@->code // 0;
                    my $reason = {
                        400 => "provider_invalid_request",
                        401 => "provider_authentication",
                        402 => "provider_billing",
                        403 => "provider_permission",
                        404 => "provider_model_unavailable",
                        429 => "provider_rate_limit"
                    }->{$status} || ($status >= 500 ? "provider_server_error" : "provider_http_error");
                    $failures{$reason} = 1;
                    last if $status ~~ [400, 401, 402, 404];
                } elsif ($@ =~ /timeout/i) {
                    $failures{provider_timeout} = 1;
                } elsif ($@->isa('LWP::UserAgent::ProtocolException')) {
                    $failures{provider_transport} = 1;
                } else {
                    $failures{provider_invalid_response} = 1;
                }
            }
            $sleep->(min(2 ** $attempt, 20));
        }
    }

    my @precedence = (
        "provider_usage_limit", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
        "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
        "provider_timeout", "provider_transport", "provider_response_too_large", "provider_invalid_json",
        "provider_missing_fields", "provider_incomplete_finish", "provider_empty_content",
        "provider_invalid_response", "provider_http_error"
    );
    for my $name (@precedence) {
        if ($failures{$name}) {
            die TranslationFailure->new($name);
        }
    }
    die TranslationFailure->new("worker_failed");
}

sub resolve_model {
    my ($model, $api_key) = @_;
    # Placeholder implementation - replace with actual logic
    return ("https://openrouter.ai/api/v1/chat/completions", $model, $api_key, "openrouter");
}

sub load_provider_environment {
    my ($path) = @_;
    $path //= do {
        my $state_dir = $ENV{OPENCLAW_STATE_DIR} || File::Spec->catdir($ENV{HOME} // $ENV{USERPROFILE}, '.openclaw');
        File::Spec->catfile($state_dir, '.env');
    };
    my @allowed = qw(OPENROUTER_API_KEY OPENAI_API_KEY OLLAMA_API_KEY ABSTRACTIONS_LOCAL_PROVIDER ABSTRACTIONS_LOCAL_API_BASE);
    my %allowed_set = map { $_ => 1 } @allowed;

    if (-f $path) {
        open my $fh, '<:encoding(UTF-8)', $path or return;
        while (my $line = <$fh>) {
            chomp $line;
            next if $line =~ /^\s*#/;
            if ($line =~ /^([^=]+)=(.*)$/) {
                my ($key, $value) = ($1, $2);
                if ($allowed_set{$key} && $value) {
                    $ENV{$key} //= $value;
                }
            }
        }
        close $fh;
    }
}

sub min {
    my ($a, $b) = @_;
    return $a < $b ? $a : $b;
}

sub all (&@) {
    my $code = shift;
    for (@_) {
        return 0 unless $code->();
    }
    return 1;
}

sub main {
    my $node;
    GetOptions("node=s" => \$node) or die "Invalid options";
    die "Missing --node argument" unless defined $node;

    eval {
        if ($node eq 'node5' && $^O eq 'MSWin32' && $ENV{LOCALAPPDATA}) {
            my $env_path = File::Spec->catfile($ENV{LOCALAPPDATA}, 'OpenClawNode5Abstractions', '.env');
            load_provider_environment($env_path);
        } else {
            load_provider_environment();
        }

        my $raw;
        {
            local $/;
            $raw = <STDIN>;
        }
        if (length($raw) > $MAX_REQUEST_BYTES) {
            die "request exceeds limit";
        }
        my $job = decode_json($raw);
        my $response = translate($job, $node, $ENV{OPENROUTER_API_KEY} // "");
        $response->{diagnostic_contract} = "provider-errors-v2";
        my $encoded = encode_json($response);
        if (length($encoded) > $MAX_RESPONSE_BYTES) {
            die "response exceeds limit";
        }
        print "$encoded\n";
        return 0;
    };
    if ($@) {
        my $reason = $@->isa('TranslationFailure') ? $@->category : "worker_input_or_system";
        print encode_json({ status => "error", reason => $reason, diagnostic_contract => "provider-errors-v2" }) . "\n";
        return 1;
    }
}

exit(main()) unless caller;
