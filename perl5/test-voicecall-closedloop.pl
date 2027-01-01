#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "d32e1a6a12f50854bac104c73d0bfd54ec3b4ab2ec6608ae29bf77cdd5affc33", "source_sha256": "42b79c302b2d495284d996f58f2d470d7b0427409ebaa7acd872d0b9a0c84b90", "target_language": "perl5"}
# test-voicecall-closedloop.mjs — portiert nach perl5
# Quelle: javascript, Manager: test-voicecall-closedloop.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Slurp;
use IPC::Run3;

# Die Funktion bundledPluginFile wird hier simuliert, da die genaue Implementierung
# in dem Original nicht gegeben ist. Wir nehmen an, sie gibt einen Pfad zurück.
# In einer realen Umgebung müsste diese Funktion die Logik aus dem Original nachbilden.
sub bundledPluginFile {
    my ($plugin_name, $test_file) = @_;
    # Simuliert die Pfadkonstruktion, die in der JS-Umgebung stattfindet.
    # Wir nehmen an, dass der Pfad einfach als Argument übergeben werden kann.
    return $test_file;
}

# Argumente für vitest zusammenstellen
my @args = (
    "run",
    "--config",
    "vitest.config.ts",
    bundledPluginFile("voice-call", "src/manager.test.ts"),
    bundledPluginFile("voice-call", "src/media-stream.test.ts"),
    "src/plugins/voice-call.plugin.test.ts",
    "--maxWorkers=1",
);

# Ausführung von vitest mit den zusammengestellten Argumenten
# execFileSync("vitest", args, { stdio: "inherit" });
# IPC::Run3 bietet eine Möglichkeit, externe Prozesse zu starten und deren I/O zu übernehmen.
# Wir verwenden hier eine einfache Systemausführung, um das Verhalten von stdio: "inherit" zu emulieren.
# In einer komplexeren Anwendung wäre IPC::Run3 oder system() mit Pipe-Handling besser.
system("vitest @args");
