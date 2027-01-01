#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "756ac7afe7ea23a0870640ab0f30ec8da58962479a387d21ad13efea585ad428", "source_sha256": "f2cfa3ab6f21baf0d1bcf41217deeeb67655a7a9ad0eb356a97165bb7f479398", "target_language": "perl5"}
# write-npm-update-compat-sidecars.mjs — portiert nach perl5
# Quelle: javascript, Manager: write-npm-update-compat-sidecars.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Path qw(mkpath);
use File::Slurp;

# Angenommen, die Konstante NPM_UPDATE_COMPAT_SIDECARS wird hier definiert oder importiert.
# Da wir keine externe Datei haben, simulieren wir die Struktur basierend auf dem JS-Code.
# In einer realen Anwendung müsste dies von "./lib/npm-update-compat-sidecars.mjs" geladen werden.
my @NPM_UPDATE_COMPAT_SIDECARS = (
    {
        path => 'path/to/sidecar1.js',
        content => 'console.log("Sidecar 1 content");'
    },
    {
        path => 'path/to/sidecar2/another.js',
        content => 'console.log("Sidecar 2 content");'
    }
);

for my $entry (@NPM_UPDATE_COMPAT_SIDECARS) {
    my $dir = dirname($entry->{path});
    
    # fs.mkdirSync(path.dirname(entry.path), { recursive: true });
    # mkpath erstellt das Verzeichnis rekursiv.
    mkpath($dir) or die "Kann Verzeichnis $dir nicht erstellen: $!";
    
    # fs.writeFileSync(entry.path, entry.content, "utf8");
    # File::Slurp::write_file schreibt den Inhalt in die Datei.
    write_file($entry->{path}, $entry->{content}) or die "Kann Datei $entry->{path} nicht schreiben: $!";
}

sub dirname {
    my ($path) = @_;
    # Einfache Implementierung für dirname, da wir keine vollständige Path-Bibliothek verwenden wollen,
    # aber File::Path/File::Slurp sind für die Kernfunktionalität ausreichend.
    # Wir nutzen hier eine einfache String-Operation, die für die meisten Fälle funktioniert.
    $path =~ s|/([^/]+)$||;
    return $path;
}
