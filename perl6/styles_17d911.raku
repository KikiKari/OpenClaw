#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "96037f5e2abfd172f57cbaa8fdd8a4d5d4b29b2f77cf9e159bc7854b1f5b6c1c", "source_sha256": "17d9118c74c9951b6bd9c5e3475b496be57f796a591823384aa44dbdad5a115d", "target_language": "perl6"}
# styles.css — portiert nach perl6
# Quelle: css, Manager: styles.css
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# Portiert aus styles.css.
#
# Erzeugt styles.css aus den im Modul deklarierten Importen und
# dem Preview-Theme. Die Struktur bleibt nachvollziehbar:
#   * die Importe werden als Liste geführt und in der Reihenfolge
#     ausgegeben,
#   * die Custom-Properties werden als Hash geführt,
#   * die Custom-Property-Referenzen werden als Referenz-Hash geführt,
#   * die Ziel-Datei wird über einen Parameter gewählt.

use lib 'lib';

# ---------------------------------------------------------------------------
# Modul mit den Daten, die das Dokument beschreibt.
# ---------------------------------------------------------------------------

sub MAIN ($target) {
    # Ziel-Datei, z. B. `./styles.css` oder `styles.css`.
    my $out = $target // './styles.css';

    # Die Importe, die das Dokument aufruft.
    my @imports = (
        './styles/base.css',
        './styles/layout.css',
        './styles/layout.mobile.css',
        './styles/components.css',
        './styles/chat.css',
        './styles/config.css',
        './styles/usage.css',
        './styles/dreams.css',
        '@create-markdown/preview/themes/system.css',
    );

    # Die Custom-Properties, die im Preview-Element definiert werden.
    my %props = (
        'cm-mono' => 'var(--mono)',
        'cm-link' => 'var(--accent)',
        'cm-info' => 'var(--info)',
        'cm-warning' => 'var(--warn)',
        'cm-success' => 'var(--ok)',
        'cm-danger' => 'var(--danger)',
    );

    # Die Custom-Property-Referenzen, die auf die obigen Properties verweisen.
    my %refs = (
        'cm-mono' => 'var(--mono)',
        'cm-link' => 'var(--accent)',
        'cm-info' => 'var(--info)',
        'cm-warning' => 'var(--warn)',
        'cm-success' => 'var(--ok)',
        'cm-danger' => 'var(--danger)',
    );

    # Ausgabe des Dokuments.
    say "@imports.join('\n')";
    say '';
    say '.cm-preview {';
    say '  ' ~ $_ for %props.keys;
    say '}';
    say '';
    say $out;
}
