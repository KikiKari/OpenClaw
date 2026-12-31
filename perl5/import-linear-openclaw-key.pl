#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "3fb7a6f43e5002884bf4a8158ebe3a467fb6d5117576510f1440ba1c5c362268", "source_sha256": "a8f632b705e82ee3f3dfc00972780ca43fc083d62c1b5cbe9de55545118c0768", "target_language": "perl5"}
# import-linear-openclaw-key.py — portiert nach perl5
# Quelle: python, Manager: import-linear-openclaw-key.py
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# Speichert den separat bereitgestellten OpenClaw Linear Schlüssel, ohne ihn offenzulegen.

# Holt den Wert aus der Umgebungsvariable IMPORT_LINEAR_OPENCLAW
my $value = $ENV{IMPORT_LINEAR_OPENCLAW};

# Prüft, ob ein gültig aussehender Linear-Schlüssel bereitgestellt wurde
if (!defined $value || $value !~ /^lin_api_/) {
    die "Ein gültig aussehender Linear-Schlüssel wurde nicht bereitgestellt; nichts importiert.\n";
}

# Führt den Befehl 'openclaw secrets store set LINEAR_OPENCLAW_API --kind secret --allow-host api.linear.app --value-file -' aus,
# wobei der Wert als Standardeingabe übergeben wird.
my $command = 'openclaw secrets store set LINEAR_OPENCLAW_API --kind secret --allow-host api.linear.app --value-file -';

# Führt den externen Befehl aus und fängt stdout/stderr ein
my $result = `$command <<< "$value"`;
my $exit_code = $? >> 8; # Holt den Exit-Code des letzten Befehls

# Prüft, ob der Import fehlgeschlagen ist
if ($exit_code != 0) {
    die "Import fehlgeschlagen; Wert zurückgehalten.\n";
}

print "LINEAR_OPENCLAW_API mit Linear Host-Einschränkung gespeichert.\n";
