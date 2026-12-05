// abstraction-provenance: {"artifact_sha256": "0d5120811e5b6a7481fc77fffb5ce5f786240203d91cd9414cc4355bdf6561b3", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "c"}
// index.html — portiert nach c
// Quelle: html, OpenClaw@main:index.html
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>

static void emit_meta_charset(FILE *out)
{
    fputs("    <meta charset=\"utf-8\" />\n", out);
}

static void emit_link(FILE *out, const char *rel, const char *href)
{
    fprintf(out, "    <link rel=\"%s\" href=\"%s\" />\n", rel, href);
}

static void emit_meta_name_content(FILE *out, const char *name, const char *content)
{
    fprintf(out, "    <meta name=\"%s\" content=\"%s\" />\n", name, content);
}

static void emit_head(FILE *out)
{
    fputs("  <head>\n", out);
    emit_meta_charset(out);
    emit_link(out, "icon", "/favicon.ico");
    emit_meta_name_content(out, "viewport", "width=device-width, initial-scale=1");
    emit_meta_name_content(out, "theme-color", "#0b1020");
    fputs("    <meta\n", out);
    fputs("      name=\"description\"\n", out);
    fputs("      content=\"OpenClaw Startseite f\xC3\xBCr Repository, Dokumentation und Frontend-Branch.\"\n", out);
    fputs("    />\n", out);
    emit_link(out, "apple-touch-icon", "/logo192.png");
    fputs("    <!--\n", out);
    fputs("      manifest.json provides metadata used when your web app is installed on a\n", out);
    fputs("      user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/\n", out);
    fputs("    -->\n", out);
    emit_link(out, "manifest", "/manifest.json");
    fputs("    <title>OpenClaw</title>\n", out);
    fputs("  </head>\n", out);
}

static void emit_body(FILE *out)
{
    fputs("  <body>\n", out);
    fputs("    <noscript>You need to enable JavaScript to run this app.</noscript>\n", out);
    fputs("    <div id=\"root\"></div>\n", out);
    fputs("    <!--\n", out);
    fputs("      This HTML file is a template.\n", out);
    fputs("      If you open it directly in the browser, you will see an empty page.\n", out);
    fputs("\n", out);
    fputs("      You can add webfonts, meta tags, or analytics to this file.\n", out);
    fputs("      The build step will place the bundled scripts into the <body> tag.\n", out);
    fputs("\n", out);
    fputs("      To begin the development, run `npm start` or `yarn start`.\n", out);
    fputs("      To create a production bundle, use `npm run build` or `yarn build`.\n", out);
    fputs("    -->\n", out);
    fputs("  </body>\n", out);
}

static void emit_document(FILE *out)
{
    fputs("<!DOCTYPE html>\n", out);
    fputs("<html lang=\"de\">\n", out);
    emit_head(out);
    emit_body(out);
    fputs("  <script type=\"module\" src=\"/src/index.jsx\"></script>\n", out);
    fputs("</html>\n", out);
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "Usage: %s <output-file>\n", argv[0]);
        return EXIT_FAILURE;
    }

    FILE *out = fopen(argv[1], "w");
    if (out == NULL) {
        perror("fopen");
        return EXIT_FAILURE;
    }

    emit_document(out);

    if (fclose(out) != 0) {
        perror("fclose");
        return EXIT_FAILURE;
    }

    return EXIT_SUCCESS;
}
