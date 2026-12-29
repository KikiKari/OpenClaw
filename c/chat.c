// abstraction-provenance: {"artifact_sha256": "dfadbde0c4e4446d9959fdeacb035747898b18d4a707eba168889d67a44cc255", "source_sha256": "f1fb75db28e47070c42c0b401c9bdae5ac468bcd98550232038e409983691fad", "target_language": "c"}
// chat.css — portiert nach c
// Quelle: css, Manager: chat.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/*
 * Generiert chat.css aus den vier zugehoerigen Stylesheets.
 *
 * Die Struktur des Ausgangsdokuments ist:
 *   @import "./chat/layout.css";
 *   @import "./chat/text.css";
 *   @import "./chat/grouped.css";
 *   @import "./chat/tool-cards.css";
 *   @import "./chat/sidebar.css";
 *
 * Die Reihenfolge der Imports ist fest und wird nicht sortiert.
 * Jeder Pfad ist relativ zur Datei, in der chat.css liegt.
 */

#define MAX_IMPORTS 5

typedef struct {
    const char *path;
    const char *basename;
} Import;

static const Import IMPORTS[] = {
    { "./chat/layout.css",     "layout.css" },
    { "./chat/text.css",       "text.css" },
    { "./chat/grouped.css",    "grouped.css" },
    { "./chat/tool-cards.css", "tool-cards.css" },
    { "./chat/sidebar.css",    "sidebar.css" }
};

static const char *OUTPUT_NAME = "chat.css";

/*
 * Schreibt eine Zeile ohne ueberstaendiges Zeilenende.
 * Fuer den letzten Eintrag der Datei wird das Zeilenende
 * trotzdem gesetzt, damit das Dokument sauber endet.
 */
static void write_line(FILE *out, const char *text)
{
    if (fputs(text, out) == EOF) {
        fclose(out);
        return NULL;
    }
    return out;
}

/*
 * Schreibt einen einzelnen @import-Auftrag.
 *
 * Der Pfad wird unveraendert ausgegeben; die Basename-Information
 * wird nur fuer die Fehlerpruefung verwendet.
 */
static void write_import(FILE *out, const Import *entry)
{
    if (write_line(out, "@import \"") == NULL) {
        return;
    }
    if (write_line(out, entry->path) == NULL) {
        return;
    }
    if (write_line(out, "\";") == NULL) {
        return;
    }
}

/*
 * Schreibt die Kopfzeile des erzeugten Dokuments.
 *
 * Die Datei hat keine Metadaten, die uebertragen werden muessten:
 * es gibt keine BOM, keine CSS-Kommentare und keine Leerzeilen.
 */
static void write_header(FILE *out)
{
    if (write_line(out, "/*") == NULL) {
        return;
    }
    if (write_line(out, " * Generiertes Stylesheet fuer das Chat-Interface.") == NULL) {
        return;
    }
    if (write_line(out, " *") == NULL) {
        return;
    }
    if (write_line(out, " * Importiert die Unterteilungen des Chat-Layouts in der") == NULL) {
        return;
    }
    if (write_line(out, " * angegebenen Reihenfolge.") == NULL) {
        return;
    }
    if (write_line(out, " */") == NULL) {
        return;
    }
    if (write_line(out, "") == NULL) {
        return;
    }
}

/*
 * Schreibt die Imports und schliesst das Dokument.
 *
 * Die Ausgabe ist deterministisch: Es wird nie sortiert,
 * nie dedupliziert und nie ein Pfad relativ zur aktuellen
 * Position umgerechnet.
 */
static void write_imports(FILE *out)
{
    for (size_t i = 0; i < MAX_IMPORTS; ++i) {
        write_import(out, &IMPORTS[i]);
    }
    if (write_line(out, "") == NULL) {
        return;
    }
}

/*
 * Prueft, ob der Pfad zur Zieldatei relativ zur Arbeitsverzeichnis-
 * basierten Position des Programms noch existiert.
 *
 * Diese Pruefung ist informativ und wird nicht fuer die Ausgabe
 * verwendet: Die erzeugte Datei ist unabhaengig davon gueltig.
 */
static int path_exists(const char *path)
{
    FILE *probe = fopen(path, "r");
    if (probe == NULL) {
        return 0;
    }
    fclose(probe);
    return 1;
}

/*
 * Hauptprogramm.
 *
 * Verwendet die Standard-Argumente:
 *   ./chat-generator <ziel-datei>
 *
 * Die Ausgabe wird in einem einzigen Durchlauf erzeugt, damit
 * die Reihenfolge der Imports nicht durch Zwischenspeicherung
 * verfuegbarer Puffer verfuehrt werden kann.
 */
int main(int argc, char *argv[])
{
    if (argc != 2) {
        fprintf(stderr, "Gebrauch: %s <ziel-datei>\n", argv[0]);
        return EXIT_FAILURE;
    }

    const char *target = argv[1];

    FILE *out = fopen(target, "w");
    if (out == NULL) {
        fprintf(stderr, "Fehler: kann \"%s\" nicht oeffnen.\n", target);
        return EXIT_FAILURE;
    }

    write_header(out);
    write_imports(out);

    fclose(out);

    /*
     * Die erzeugte Datei ist eine reine Importliste.
     * Eine Pruefung der Quelldateien ist nur informativ.
     */
    for (size_t i = 0; i < MAX_IMPORTS; ++i) {
        if (!path_exists(IMPORTS[i].path)) {
            fprintf(stderr, "Hinweis: \"%s\" wurde nicht gefunden.\n",
                    IMPORTS[i].path);
        }
    }

    return EXIT_SUCCESS;
}
