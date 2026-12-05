// abstraction-provenance: {"artifact_sha256": "0803890dd59b7792ec5debf8b8e6c7f40299252506c4fc03d4f291ab8b9118d7", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "c"}
// index.css — portiert nach c
// Quelle: css, OpenClaw@main:src/index.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>

typedef struct {
    const char *property;
    const char *value;
} Declaration;

typedef struct {
    const char *selector;
    const Declaration *declarations;
    size_t declaration_count;
} Rule;

static void write_rule(FILE *out, const Rule *rule)
{
    size_t i;

    fprintf(out, "%s {\n", rule->selector);
    for (i = 0; i < rule->declaration_count; i++) {
        fprintf(out, "  %s: %s;\n",
                rule->declarations[i].property,
                rule->declarations[i].value);
    }
    fputs("}\n", out);
}

int main(int argc, char **argv)
{
    static const Declaration body_declarations[] = {
        { "margin", "0" },
        { "font-family",
          "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',\n"
          "    'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',\n"
          "    sans-serif" },
        { "-webkit-font-smoothing", "antialiased" },
        { "-moz-osx-font-smoothing", "grayscale" }
    };
    static const Declaration code_declarations[] = {
        { "font-family",
          "source-code-pro, Menlo, Monaco, Consolas, 'Courier New',\n"
          "    monospace" }
    };
    static const Rule rules[] = {
        { "body", body_declarations,
          sizeof body_declarations / sizeof body_declarations[0] },
        { "code", code_declarations,
          sizeof code_declarations / sizeof code_declarations[0] }
    };
    FILE *out;
    size_t i;

    if (argc != 2) {
        fprintf(stderr, "Usage: %s <output-file>\n", argv[0]);
        return EXIT_FAILURE;
    }

    out = fopen(argv[1], "w");
    if (out == NULL) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    for (i = 0; i < sizeof rules / sizeof rules[0]; i++) {
        if (i > 0) {
            fputc('\n', out);
        }
        write_rule(out, &rules[i]);
    }

    if (fclose(out) != 0) {
        perror(argv[1]);
        return EXIT_FAILURE;
    }

    return EXIT_SUCCESS;
}
