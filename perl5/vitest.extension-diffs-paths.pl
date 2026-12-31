#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "19e07206c0f88b435e6d682dd51a745e5b7a5595ffad5e1723ba45d8576deb52", "source_sha256": "772ccf243e38e74e8ff1dae4c030baec55ac363b783f983ab79831585dbefe61", "target_language": "perl5"}
# vitest.extension-diffs-paths.mjs — portiert nach perl5
# Quelle: javascript, Manager: vitest.extension-diffs-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# Die Wurzeln der Diff-Erweiterungstests
my @diffs_extension_test_roots = ("extensions/diffs");

# Prüft, ob ein gegebenes Wurzelverzeichnis ein Diff-Erweiterungs-Wurzelverzeichnis ist.
sub is_diffs_extension_root {
  my ($root) = @_;
  # Prüft, ob das übergebene Wurzelverzeichnis in der Liste der Diff-Erweiterungs-Wurzelverzeichnisse enthalten ist.
  for my $root_path (@diffs_extension_test_roots) {
    if ($root eq $root_path) {
      return 1;
    }
  }
  return 0;
}

# Exportiere die Konstante (in Perl wird dies oft durch globale Variablen oder Subroutinen erreicht)
# Für die einfache Portierung stellen wir die Funktion bereit, die die Logik enthält.
# Wenn die Konstante extern benötigt wird, müsste sie als globale Variable verfügbar sein.
# Hier wird die Funktion bereitgestellt, die die Logik des ursprünglichen Moduls abbildet.

# Beispiel für die Nutzung (optional, dient zur Verifizierung)
# print is_diffs_extension_root("extensions/diffs") ? "True\n" : "False\n";
# print is_diffs_extension_root("other/path") ? "True\n" : "False\n";
