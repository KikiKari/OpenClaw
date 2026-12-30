#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "f567b1bb0bbc22de6b535270c967e033728fe8fb4bb000baea423cee5c863f6b", "source_sha256": "eb329c9ad90fe7f2c211dd5d35aed9557a4387c1092c4569ebb4e3f4db2d3557", "target_language": "perl6"}
# setup-secret-write.sh — portiert nach perl6
# Quelle: shell, workspace@local:scripts/setup-secret-write.sh
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

use v6;

sub run-checked(*@args) {
    my $proc = run |@args;
    die "Command failed: {@args.join(' ')}\n" unless $proc.exitcode == 0;
}

my $env-proc = run 'bash', '-c',
    q{set -euo pipefail; source /home/openclaw/.config/openclaw/env; printf '%s\0%s' "$OPENROUTER_API_KEY" "$OPENAI_API_KEY"},
    :out;

my $env-data = $env-proc.out.slurp(:bin).decode;
die "Failed to load environment file\n" unless $env-proc.exitcode == 0;

my $separator = $env-data.index("\0");
die "Failed to read API keys\n" unless $separator.defined;

my $openrouter-api-key = $env-data.substr(0, $separator);
my $openai-api-key = $env-data.substr($separator + 1);

sub json-quote(Str $value --> Str) {
    my $quoted = '"';

    for $value.ords -> $code {
        given $code {
            when 34 { $quoted ~= "\\\"" }
            when 92 { $quoted ~= "\\\\" }
            when 8  { $quoted ~= "\\b" }
            when 9  { $quoted ~= "\\t" }
            when 10 { $quoted ~= "\\n" }
            when 12 { $quoted ~= "\\f" }
            when 13 { $quoted ~= "\\r" }
            default {
                if $code < 32 {
                    $quoted ~= sprintf("\\u%04x", $code);
                } else {
                    $quoted ~= $code.chr;
                }
            }
        }
    }

    $quoted ~ '"'
}

my $secrets-dir = '/secret-store';
my $yaml-path = '/home/openclaw/.openclaw/workspace/memory/model-pools.yaml';

run-checked('sudo', 'mkdir', '-p', $secrets-dir);
run-checked('sudo', 'chmod', '750', $secrets-dir);
run-checked('sudo', 'chown', 'openclaw:openclaw', $secrets-dir);

sub write-with-sudo-tee(Str $path, Str $content) {
    my $writer = Proc::Async.new('sudo', 'tee', $path);
    $writer.stdout.tap(-> $chunk { });
    my $completion = $writer.start;
    $writer.write($content.encode);
    $writer.close-stdin;
    my $result = await $completion;
    die "Failed to write $path\n" unless $result.exitcode == 0;
}

write-with-sudo-tee(
    "$secrets-dir/default-model.json",
    '{ "provider": "openrouter", "token": ' ~ json-quote($openrouter-api-key) ~ " }\n"
);

write-with-sudo-tee(
    "$secrets-dir/proxy-model.json",
    '{ "provider": "openai", "token": ' ~ json-quote($openai-api-key) ~ " }\n"
);

run-checked(
    'sudo',
    'chmod',
    '600',
    "$secrets-dir/default-model.json",
    "$secrets-dir/proxy-model.json"
);

my $yaml-content = q:to/YAMLCONTENT/;
pools:
  - name: pool_default
    id: default
    model: openrouter/moonshotai/kimi-k3
    weight: 0.8
    secretsPath: /secret-store/default-model.json

  - name: pool_proxy
    id: proxy
    model: openrouter/auto
    weight: 0.2
    secretsPath: /secret-store/proxy-model.json

routing:
  - name: latency_and_error_based
    criteria:
      - latency_ms: "< 200"
      - error_rate_pct: "< 1"
    route_to: pool_default
  - name: fallback_if_issues
    criteria:
      - latency_ms: ">= 200"
      - error_rate_pct: ">= 1"
    route_to: pool_proxy

fallbacks:
  - model: openrouter/moonshotai/kimi-k3
  - model: openai/gpt-5.6-luna

logging:
  events:
    request_decisions: true
    memory_store_path: /memory/logs/model-routing.log
  retention_days: 14

security:
  secrets_encryption: true
  access_control:
    - role: model-operator
      allow: [read, write]
    - role: monitor
      allow: [read]
YAMLCONTENT

spurt $yaml-path, $yaml-content;

say '=== ERLEDIGT ===';
say 'Secrets:';
run-checked('sudo', 'ls', '-la', "$secrets-dir/");
say '';
say "YAML: $yaml-path";
run-checked('ls', '-la', $yaml-path);
