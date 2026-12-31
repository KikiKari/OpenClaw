#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "26610585bcdfa0c385aa356fd802e23202e0f71cc5e4675df3ec2af6f18e01ae", "source_sha256": "0ec15681a46fa41b8e68bcd7bcdfee2aaa908a20599e4d365c8d34913d2b9586", "target_language": "perl5"}
# vitest.extension-provider-paths.mjs — portiert nach perl5
# Quelle: javascript, Manager: vitest.extension-provider-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

my $bundled_plugin_root = sub {
    my ($id) = @_;
    return "/path/to/bundled/plugins/$id";
};

my @provider_extension_ids = (
    "amazon-bedrock",
    "amazon-bedrock-mantle",
    "anthropic",
    "anthropic-vertex",
    "byteplus",
    "chutes",
    "comfy",
    "deepseek",
    "github-copilot",
    "google",
    "groq",
    "huggingface",
    "kimi-coding",
    "microsoft",
    "microsoft-foundry",
    "minimax",
    "mistral",
    "qwen",
    "moonshot",
    "nvidia",
    "ollama",
    "openai",
    "openrouter",
    "qianfan",
    "stepfun",
    "together",
    "venice",
    "volcengine",
    "xai",
    "zai",
);

my @provider_extension_test_roots;
foreach my $id (@provider_extension_ids) {
    push @provider_extension_test_roots, $bundled_plugin_root->($id);
}

sub is_provider_extension_root {
    my ($root) = @_;
    return 1 if grep { $_ eq $root } @provider_extension_test_roots;
    return 0;
}
