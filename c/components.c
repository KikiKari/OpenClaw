// abstraction-provenance: {"artifact_sha256": "013cd379f733b615c07da9a4fc0014b244ba24266863d6b2d78d357d973c9c47", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "c"}
// components.css — portiert nach c
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/components.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <ctype.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef enum {
    NODE_STATEMENT,
    NODE_BLOCK
} NodeType;

typedef struct Node {
    NodeType type;
    char *text;
    struct Node *children;
    struct Node *next;
} Node;

typedef struct {
    const char *source;
    size_t length;
    size_t position;
    int failed;
} Parser;

static void fail(const char *message)
{
    fprintf(stderr, "%s\n", message);
    exit(EXIT_FAILURE);
}

static char *copy_trimmed(const char *text, size_t length)
{
    size_t start = 0;
    size_t end = length;

    while (start < end && isspace((unsigned char)text[start]))
        start++;
    while (end > start && isspace((unsigned char)text[end - 1]))
        end--;

    char *result = malloc(end - start + 1);
    if (result == NULL)
        fail("Speicher konnte nicht reserviert werden.");

    memcpy(result, text + start, end - start);
    result[end - start] = '\0';
    return result;
}

static Node *new_node(NodeType type, const char *text, size_t length)
{
    Node *node = calloc(1, sizeof(*node));
    if (node == NULL)
        fail("Speicher konnte nicht reserviert werden.");

    node->type = type;
    node->text = copy_trimmed(text, length);
    return node;
}

static void append_node(Node **head, Node ***tail, Node *node)
{
    **tail = node;
    *tail = &node->next;
    (void)head;
}

static void skip_quoted_or_comment(Parser *parser, char quote)
{
    const char *source = parser->source;

    if (quote == '/' && parser->position + 1 < parser->length &&
        source[parser->position + 1] == '*') {
        parser->position += 2;
        while (parser->position + 1 < parser->length &&
               !(source[parser->position] == '*' &&
                 source[parser->position + 1] == '/')) {
            parser->position++;
        }
        if (parser->position + 1 < parser->length)
            parser->position += 2;
        return;
    }

    parser->position++;
    while (parser->position < parser->length) {
        char current = source[parser->position++];
        if (current == '\\' && parser->position < parser->length) {
            parser->position++;
            continue;
        }
        if (current == quote)
            return;
    }
}

static Node *parse_nodes(Parser *parser, int inside_block)
{
    Node *head = NULL;
    Node **tail = &head;
    size_t start = parser->position;
    unsigned parentheses = 0;
    unsigned brackets = 0;

    while (parser->position < parser->length) {
        char current = parser->source[parser->position];

        if (current == '"' || current == '\'') {
            skip_quoted_or_comment(parser, current);
            continue;
        }

        if (current == '/' && parser->position + 1 < parser->length &&
            parser->source[parser->position + 1] == '*') {
            skip_quoted_or_comment(parser, '/');
            continue;
        }

        if (current == '\\' && parser->position + 1 < parser->length) {
            parser->position += 2;
            continue;
        }

        if (current == '(') {
            parentheses++;
            parser->position++;
            continue;
        }
        if (current == ')' && parentheses > 0) {
            parentheses--;
            parser->position++;
            continue;
        }
        if (current == '[') {
            brackets++;
            parser->position++;
            continue;
        }
        if (current == ']' && brackets > 0) {
            brackets--;
            parser->position++;
            continue;
        }

        if (parentheses == 0 && brackets == 0 && current == '{') {
            Node *node = new_node(NODE_BLOCK, parser->source + start,
                                  parser->position - start);
            parser->position++;
            node->children = parse_nodes(parser, 1);
            if (parser->failed)
                return head;
            append_node(&head, &tail, node);
            start = parser->position;
            continue;
        }

        if (parentheses == 0 && brackets == 0 && current == ';') {
            Node *node = new_node(NODE_STATEMENT, parser->source + start,
                                  parser->position - start + 1);
            append_node(&head, &tail, node);
            parser->position++;
            start = parser->position;
            continue;
        }

        if (parentheses == 0 && brackets == 0 && current == '}') {
            if (!inside_block) {
                parser->failed = 1;
                return head;
            }

            if (parser->position > start) {
                Node *node = new_node(NODE_STATEMENT, parser->source + start,
                                      parser->position - start);
                append_node(&head, &tail, node);
            }
            parser->position++;
            return head;
        }

        parser->position++;
    }

    if (inside_block) {
        parser->failed = 1;
        return head;
    }

    if (parser->position > start) {
        Node *node = new_node(NODE_STATEMENT, parser->source + start,
                              parser->position - start);
        append_node(&head, &tail, node);
    }

    return head;
}

static void write_indent(FILE *output, unsigned depth)
{
    for (unsigned i = 0; i < depth; i++)
        fputs("  ", output);
}

static void write_nodes(FILE *output, const Node *node, unsigned depth)
{
    for (; node != NULL; node = node->next) {
        if (node->text[0] == '\0')
            continue;

        write_indent(output, depth);
        fputs(node->text, output);

        if (node->type == NODE_STATEMENT) {
            fputc('\n', output);
        } else {
            fputs(" {\n", output);
            write_nodes(output, node->children, depth + 1);
            write_indent(output, depth);
            fputs("}\n", output);
        }
    }
}

static void free_nodes(Node *node)
{
    while (node != NULL) {
        Node *next = node->next;
        free_nodes(node->children);
        free(node->text);
        free(node);
        node = next;
    }
}

static char *read_file(const char *path, size_t *length)
{
    FILE *input = fopen(path, "rb");
    if (input == NULL) {
        fprintf(stderr, "Kann %s nicht öffnen: %s\n", path, strerror(errno));
        exit(EXIT_FAILURE);
    }

    size_t capacity = 8192;
    size_t used = 0;
    char *buffer = malloc(capacity);
    if (buffer == NULL)
        fail("Speicher konnte nicht reserviert werden.");

    for (;;) {
        if (used == capacity) {
            if (capacity > (size_t)-1 / 2)
                fail("Die Eingabedatei ist zu groß.");
            capacity *= 2;
            char *grown = realloc(buffer, capacity);
            if (grown == NULL)
                fail("Speicher konnte nicht reserviert werden.");
            buffer = grown;
        }

        size_t count = fread(buffer + used, 1, capacity - used, input);
        used += count;

        if (count == 0) {
            if (ferror(input)) {
                fclose(input);
                free(buffer);
                fail("Fehler beim Lesen der Eingabedatei.");
            }
            break;
        }
    }

    if (fclose(input) != 0) {
        free(buffer);
        fail("Fehler beim Schließen der Eingabedatei.");
    }

    *length = used;
    return buffer;
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "Verwendung: %s AUSGABEDATEI\n", argv[0]);
        return EXIT_FAILURE;
    }

    size_t source_length;
    char *source = read_file("components.css", &source_length);

    Parser parser = {
        .source = source,
        .length = source_length,
        .position = 0,
        .failed = 0
    };

    Node *document = parse_nodes(&parser, 0);
    if (parser.failed) {
        free_nodes(document);
        free(source);
        fail("Die CSS-Datei enthält eine unausgeglichene Blockstruktur.");
    }

    FILE *output = fopen(argv[1], "wb");
    if (output == NULL) {
        fprintf(stderr, "Kann %s nicht öffnen: %s\n", argv[1], strerror(errno));
        free_nodes(document);
        free(source);
        return EXIT_FAILURE;
    }

    write_nodes(output, document, 0);

    int failed = ferror(output);
    if (fclose(output) != 0)
        failed = 1;

    free_nodes(document);
    free(source);

    if (failed) {
        fprintf(stderr, "Fehler beim Schreiben der Ausgabedatei.\n");
        return EXIT_FAILURE;
    }

    return EXIT_SUCCESS;
}
