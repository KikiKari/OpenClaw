#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "1010fb16edfc00fd0c94fe63fc674ebce4a74bc44f0b690d68d3298d589dbda5", "source_sha256": "b55908db45706489ab409ad37a38a1d2cd139e2b674bb5ec418f798a69c43074", "target_language": "perl5"}
# vitest.extension-matrix-paths.mjs — portiert nach perl5
# Quelle: javascript, Manager: vitest.extension-matrix-paths.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use File::Spec;
use File::Basename;

# Simuliert den Import von bundledPluginRoot.
# Da der Pfad ../../scripts/lib/bundled-plugin-paths.mjs nicht existiert,
# definieren wir eine Funktion, die das Verhalten simuliert.
# In einer echten Umgebung wuerde dies eine externe Abhaengigkeit laden.
sub bundledPluginRoot {
    my ($id) = @_;
    # Simuliert den Pfad zur Plugin-Root-Ordner basierend auf der ID.
    # Da der genaue Pfad des Quellcodes nicht bekannt ist, verwenden wir
    # eine relative Logik, die dem Original entspricht.
    # Wir nehmen an, dass der Skript-Ordner relativ zum aktuellen Laufzeitverzeichnis liegt.
    my $plugin_root = File::Spec->catfile(
        File::Spec->rel2abs('../../scripts/lib'),
        $id
    );
    return $plugin_root;
}

# Konstante fuer die Matrix-Erweiterungs-IDs
my @matrix_extension_ids = ('matrix');

# Berechnet die Test-Roots fuer jede ID
my @matrix_extension_test_roots = map { bundledPluginRoot($_) } @matrix_extension_ids;

# Funktion, um zu ueberpruefen, ob ein gegebener Pfad eine Matrix-Erweiterungs-Root ist
sub is_matrix_extension_root {
    my ($root) = @_;
    return 1 if grep { $_ eq $root } @matrix_extension_test_roots;
    return 0;
}

# Exportiere die Daten und die Funktion fuer die Verwendung durch andere Module
# In Perl wird dies typischerweise durch 'use' oder 'require' importiert.
# Hier stellen wir sicher, dass die Daten und die Funktion im Modulnamen
# (vitest.extension-matrix-paths) zur Verfuegung stehen.

# Da wir keine explizite Export-Liste wie in ES-Modulen haben,
# stellen wir sicher, dass die Variablen und die Funktion im Modulnamen
# (vitest.extension-matrix-paths) zur Verfuegung stehen.
# In einer echten Module-Struktur wuerde man 'Exporter' verwenden.
# Fuer diesen Kontext (Skript-Portierung) sind die globalen Bindungen
# innerhalb des Moduls ausreichend, wenn es als Modul geladen wird.

# Fuer die Kompatibilitaet mit 'use vitest::extension::matrix::paths' oder ahnlich:
package vitest::extension::matrix::paths;

# Die Daten werden hier als Package-Variablen gespeichert
our @EXPORT_OK = qw(is_matrix_extension_root);
our @matrix_extension_ids = ('matrix');
our @matrix_extension_test_roots = map { bundledPluginRoot($_) } @matrix_extension_ids;

# Die Funktion wird ueber EXPORT_OK exportiert
sub is_matrix_extension_root {
    my ($root) = @_;
    return 1 if grep { $_ eq $root } @matrix_extension_test_roots;
    return 0;
}

# Wenn das Modul direkt als Skript ausgefuehrt wird, sind die Daten
# unter den Package-Namen erreichbar.
1;
