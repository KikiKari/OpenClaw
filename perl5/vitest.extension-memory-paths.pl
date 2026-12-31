#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "f1cf2a731f1a33d7a9bbb0293cf3c9b2eb73d2f9a7982b69f3cbe56051cc332e", "source_sha256": "cace0e0fd72c9f36edfb4cd07de25381a6d13452b0e67aea964c3e5d708540f9", "target_language": "perl5"}
# vitest.extension-memory-paths.mjs — portiert nach perl5
# Quelle: javascript, Manager: vitest.extension-memory-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# Die Wurzeln der Memory-Erweiterungen für Tests
my @memory_extension_test_roots = (
  "extensions/memory-core",
  "extensions/memory-lancedb",
  "extensions/memory-wiki",
);

# Prüft, ob ein gegebener Pfad eine Wurzel der Memory-Erweiterung ist
sub is_memory_extension_root {
  my ($root) = @_;
  # Prüft, ob der gegebene Pfad in der Liste der Wurzeln enthalten ist
  return grep { $_ eq $root } @memory_extension_test_roots;
}

# Exportiere die Konstante (in Perl wird dies oft durch globale Variablen oder Subroutinen erreicht)
# Für die einfache Portierung stellen wir die Liste global bereit.
# Wenn dies in einem Modul verwendet werden soll, müsste es als Teil eines Pakets definiert werden.
# Hier wird die Funktion als primärer Export betrachtet.

# Beispiel für die Verwendung (optional, zur Verifizierung)
# use constant MEMORY_EXTENSION_TEST_ROOTS => \@memory_extension_test_roots;
# print "Ist 'extensions/memory-core' eine Wurzel? " . (is_memory_extension_root("extensions/memory-core") ? "Ja\n" : "Nein\n");
# print "Ist 'other/path' eine Wurzel? " . (is_memory_extension_root("other/path") ? "Ja\n" : "Nein\n");
