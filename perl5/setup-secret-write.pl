#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "a8400d2187b695c99f69b2a74f74ee7c4d1cfe6aff6c95004db5176439c12206", "source_sha256": "eb329c9ad90fe7f2c211dd5d35aed9557a4387c1092c4569ebb4e3f4db2d3557", "target_language": "perl5"}
# setup-secret-write.sh — portiert nach perl5
# Quelle: shell, Manager: setup-secret-write.sh
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Getopt::Long;
use File::Path qw(make_path);
use Exception::Class (
    SetupError => 'Exception::Class::Base',
);

# Konfiguration
my $SECRETS_DIR = '/secret-store';
my $YAML_FILE   = '/home/openclaw/.openclaw/workspace/memory/model-pools.yaml';

# Umgebungsvariablen laden (Simulation von source /home/openclaw/.config/openclaw/env)
# In einer echten Umgebung wuerde man hier eval { source ... } machen, aber in Perl
# lesen wir die Variablen direkt aus dem Prozessumfeld.
my $OPENROUTER_API_KEY = $ENV{OPENROUTER_API_KEY};
my $OPENAI_API_KEY     = $ENV{OPENAI_API_KEY};

# Fehlerbehandlung fuer sudo Befehle
sub run_sudo {
    my ($cmd) = @_;
    my $result = `sudo $cmd 2>&1`;
    if ($?) {
        die "Fehler beim Ausfuehren von '$cmd': $result\n";
    }
    return $result;
}

# Hauptprogramm
sub main {
    # 1. Secrets-Verzeichnis erstellen
    make_path($SECRETS_DIR, { mode => 0750 });
    chown('openclaw', 'openclaw', $SECRETS_DIR);
    chmod(0750, $SECRETS_DIR);

    # 2. default-model.json erstellen
    my $default_json = "{ \"provider\": \"openrouter\", \"token\": \"${OPENROUTER_API_KEY}\" }";
    open(my $fh, '>', "$SECRETS_DIR/default-model.json") or die "Konnte '$SECRETS_DIR/default-model.json' nicht erstellen: $!";
    print $fh $default_json;
    close($fh);
    chmod(0600, "$SECRETS_DIR/default-model.json");

    # 3. proxy-model.json erstellen
    my $proxy_json = "{ \"provider\": \"openai\", \"token\": \"${OPENAI_API_KEY}\" }";
    open(my $fh2, '>', "$SECRETS_DIR/proxy-model.json") or die "Konnte '$SECRETS_DIR/proxy-model.json' nicht erstellen: $!";
    print $fh2 $proxy_json;
    close($fh2);
    chmod(0600, "$SECRETS_DIR/proxy-model.json");

    # 4. YAML-Datei erstellen
    my $yaml_content = <<'YAMLCONTENT';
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

    open(my $fh_yaml, '>', $YAML_FILE) or die "Konnte '$YAML_FILE' nicht erstellen: $!";
    print $fh_yaml $yaml_content;
    close($fh_yaml);

    # 5. Ausgabe
    print "=== ERLEDIGT ===\n";
    print "Secrets:\n";
    run_sudo("ls -la $SECRETS_DIR/");
    print "\n";
    print "YAML: $YAML_FILE\n";
    system("ls -la $YAML_FILE");
}

main();
