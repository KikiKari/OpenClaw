// abstraction-provenance: {"artifact_sha256": "e19725688d96f39a64c0162d891971bf34ff519a10f120dd6c45ebed5e1c6953", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "c"}
// App.css — portiert nach c
// Quelle: css, OpenClaw@main:src/App.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    char  *data;
    size_t len;
    size_t cap;
} Buf;

static void die_oom(void)
{
    fputs("out of memory\n", stderr);
    exit(EXIT_FAILURE);
}

static void buf_init(Buf *b)
{
    b->cap = 1024;
    b->len = 0;
    b->data = (char *)malloc(b->cap);
    if (b->data == NULL) die_oom();
    b->data[0] = '\0';
}

static void buf_reserve(Buf *b, size_t extra)
{
    size_t need = b->len + extra + 1;
    char *p;

    if (need <= b->cap) return;
    while (b->cap < need) b->cap *= 2;
    p = (char *)realloc(b->data, b->cap);
    if (p == NULL) die_oom();
    b->data = p;
}

static void buf_putc(Buf *b, char c)
{
    buf_reserve(b, 1);
    b->data[b->len++] = c;
    b->data[b->len] = '\0';
}

static void buf_puts(Buf *b, const char *s)
{
    size_t n = strlen(s);

    buf_reserve(b, n);
    memcpy(b->data + b->len, s, n);
    b->len += n;
    b->data[b->len] = '\0';
}

static void buf_free(Buf *b)
{
    free(b->data);
    b->data = NULL;
    b->len = 0;
    b->cap = 0;
}

/* CSS-Struktur: Regel oeffnen, Deklarationen, Regel schliessen. */
static void css_rule_open(Buf *b, const char *selector)
{
    buf_puts(b, selector);
    buf_puts(b, " {\n");
}

static void css_decl(Buf *b, const char *prop, const char *value)
{
    const char *p;

    buf_puts(b, "  ");
    buf_puts(b, prop);
    buf_putc(b, ':');
    if (value[0] != '\n') buf_putc(b, ' ');
    for (p = value; *p != '\0'; ++p) {
        if (*p == '\n') {
            buf_putc(b, '\n');
            buf_puts(b, "    ");
        } else {
            buf_putc(b, *p);
        }
    }
    buf_puts(b, ";\n");
}

static void css_rule_close(Buf *b)
{
    buf_puts(b, "}\n\n");
}

static void build_css(Buf *b)
{
    css_rule_open(b, ":root");
    css_decl(b, "color-scheme", "dark");
    css_decl(b, "font-family",
             "Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "
             "\"Segoe UI\", sans-serif");
    css_decl(b, "background", "#0b1020");
    css_decl(b, "color", "#eef2ff");
    css_rule_close(b);

    css_rule_open(b, "*");
    css_decl(b, "box-sizing", "border-box");
    css_rule_close(b);

    css_rule_open(b, "body");
    css_decl(b, "margin", "0");
    css_decl(b, "min-width", "320px");
    css_decl(b, "min-height", "100vh");
    css_decl(b, "background",
             "\n"
             "radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem),\n"
             "radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem),\n"
             "linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)");
    css_rule_close(b);

    css_rule_open(b, ".page-shell");
    css_decl(b, "min-height", "100vh");
    css_decl(b, "display", "grid");
    css_decl(b, "place-items", "center");
    css_decl(b, "padding", "2rem");
    css_rule_close(b);

    css_rule_open(b, ".hero-card");
    css_decl(b, "width", "min(100%, 56rem)");
    css_decl(b, "padding", "clamp(2rem, 6vw, 4.5rem)");
    css_decl(b, "border", "1px solid rgba(148, 163, 184, 0.28)");
    css_decl(b, "border-radius", "2rem");
    css_decl(b, "background", "rgba(15, 23, 42, 0.72)");
    css_decl(b, "box-shadow", "0 2rem 6rem rgba(0, 0, 0, 0.35)");
    css_decl(b, "backdrop-filter", "blur(18px)");
    css_rule_close(b);

    css_rule_open(b, ".eyebrow");
    css_decl(b, "margin", "0 0 1rem");
    css_decl(b, "color", "#67e8f9");
    css_decl(b, "font-size", "0.8rem");
    css_decl(b, "font-weight", "700");
    css_decl(b, "letter-spacing", "0.18em");
    css_decl(b, "text-transform", "uppercase");
    css_rule_close(b);

    css_rule_open(b, "h1");
    css_decl(b, "margin", "0");
    css_decl(b, "max-width", "12ch");
    css_decl(b, "font-size", "clamp(2.75rem, 8vw, 6rem)");
    css_decl(b, "line-height", "0.95");
    css_decl(b, "letter-spacing", "-0.06em");
    css_rule_close(b);

    css_rule_open(b, ".lead");
    css_decl(b, "margin", "1.5rem 0 0");
    css_decl(b, "max-width", "42rem");
    css_decl(b, "color", "#cbd5e1");
    css_decl(b, "font-size", "clamp(1.05rem, 2vw, 1.35rem)");
    css_decl(b, "line-height", "1.65");
    css_rule_close(b);

    css_rule_open(b, ".link-grid");
    css_decl(b, "display", "grid");
    css_decl(b, "gap", "0.85rem");
    css_decl(b, "margin-top", "2rem");
    css_rule_close(b);

    css_rule_open(b, ".link-grid a");
    css_decl(b, "display", "flex");
    css_decl(b, "align-items", "center");
    css_decl(b, "justify-content", "space-between");
    css_decl(b, "gap", "1rem");
    css_decl(b, "padding", "1rem 1.15rem");
    css_decl(b, "border", "1px solid rgba(148, 163, 184, 0.25)");
    css_decl(b, "border-radius", "1rem");
    css_decl(b, "color", "#f8fafc");
    css_decl(b, "text-decoration", "none");
    css_decl(b, "background", "rgba(255, 255, 255, 0.06)");
    css_rule_close(b);

    css_rule_open(b, ".link-grid a:hover,\n.link-grid a:focus-visible");
    css_decl(b, "border-color", "rgba(103, 232, 249, 0.75)");
    css_decl(b, "outline", "none");
    css_decl(b, "background", "rgba(103, 232, 249, 0.12)");
    css_rule_close(b);
}

int main(int argc, char **argv)
{
    Buf b;
    FILE *f;

    if (argc != 2) {
        fprintf(stderr, "Usage: %s <output-file>\n", argv[0]);
        return EXIT_FAILURE;
    }

    buf_init(&b);
    build_css(&b);

    /* Abschliessende Leerzeile auf einen einzelnen Zeilenumbruch reduzieren. */
    while (b.len >= 2 && b.data[b.len - 1] == '\n' && b.data[b.len - 2] == '\n') {
        b.data[--b.len] = '\0';
    }

    f = fopen(argv[1], "wb");
    if (f == NULL) {
        fprintf(stderr, "cannot open %s\n", argv[1]);
        buf_free(&b);
        return EXIT_FAILURE;
    }
    if (fwrite(b.data, 1, b.len, f) != b.len) {
        fputs("write error\n", stderr);
        fclose(f);
        buf_free(&b);
        return EXIT_FAILURE;
    }
    fclose(f);
    buf_free(&b);
    return EXIT_SUCCESS;
}
