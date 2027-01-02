#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "8e706454b09f036f00b99ba7faa792589d9539e2e6feec96ed6278c21e888780", "source_sha256": "2dd44c369d083860cbf23ad781ac1759102dc371c82779727c07beb44fbdd646", "target_language": "perl5"}
# model_provider.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_provider.py
# auch in: OpenClaw@gateway1:plugins/abstractions-transport/model_provider.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

my %DOCKER_MODELS = (
    "mimo-v2.6:9b"                  => "ai/mimo-v2.6:9b",
    "qwen3.5:9b"                    => "ai/qwen3.5:9b",
    "qwen3.5:4b"                    => "ai/qwen3.5:4b",
    "gemma4:e4b"                    => "ai/gemma4:e4b",
    "qwen3-coder:30b"               => "ai/qwen3-coder:30B",
    "deepcoder:14b-preview-q4_K_M"  => "ai/deepcoder-preview:14B-Q4_K_M",
    "gemma4:12b"                    => "ai/gemma4:12b",
    "ministral-3:14b"               => "ai/ministral3:14B",
    "deepseek-r1:8b"                => "ai/deepseek-r1-distill-llama:8B-Q4_K_M",
    "ministral-3:8b"                => "ai/ministral3:8B",
    "qwen3:8b"                      => "ai/qwen3:8b",
    "embeddinggemma-2:270m"         => "ai/embeddinggemma-2",
);

sub _strip {
    my ($s) = @_;
    return "" unless defined $s;
    $s =~ s/\A\s+//;
    $s =~ s/\s+\z//;
    return $s;
}

sub _env_get {
    my ($env, $key, $default) = @_;
    if (ref($env) eq 'HASH') {
        return (exists $env->{$key} && defined $env->{$key}) ? $env->{$key} : $default;
    }
    return (exists $ENV{$key} && defined $ENV{$key}) ? $ENV{$key} : $default;
}

# Return (URL, provider model, credential, provider) without logging secrets.
sub resolve_model {
    my ($model, $openrouter_key, $environ) = @_;
    my $env = defined $environ ? $environ : \%ENV;

    if ($model =~ /^openai\// || $model eq "gpt-6.1-terra" || $model eq "gpt-5.6-terra") {
        my $name = $model =~ /^openai\// ? substr($model, length("openai/")) : $model;
        return (
            "https://api.openai.com/v1/chat/completions",
            $name,
            _strip(_env_get($env, "OPENAI_API_KEY", "")),
            "openai"
        );
    }

    if ($model =~ /^ollama\// || $model =~ /^ai\//) {
        my $docker = _env_get($env, "ABSTRACTIONS_LOCAL_PROVIDER", "ollama") eq "docker";
        my $default = $docker
            ? "http://model-runner.docker.internal/engines/v1"
            : "http://127.0.0.1:11434/v1";
        my $base = _env_get($env, "ABSTRACTIONS_LOCAL_API_BASE", $default);
        $base =~ s{/+\z}{};
        my $name = $model =~ /^ollama\// ? substr($model, length("ollama/")) : $model;
        if ($docker && $model =~ /^ollama\//) {
            $name = exists $DOCKER_MODELS{$name} ? $DOCKER_MODELS{$name} : $name;
        }
        return (
            $base . "/chat/completions",
            $name,
            _strip(_env_get($env, "OLLAMA_API_KEY", "")),
            $docker ? "docker" : "ollama"
        );
    }

    # OpenRouter's virtual routing model itself is named "openrouter/auto".
    my $name;
    if ($model eq "openrouter/auto" || $model eq "openrouter/auto-code") {
        $name = $model;
    } elsif ($model =~ /^openrouter\//) {
        $name = substr($model, length("openrouter/"));
    } else {
        $name = $model;
    }
    return (
        "https://openrouter.ai/api/v1/chat/completions",
        $name,
        _strip($openrouter_key),
        "openrouter"
    );
}

1;
