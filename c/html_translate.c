// abstraction-provenance: {"artifact_sha256": "f650dd0fe4e56485deb804560ef4345dc2c88d006932991f94bcf1179d81b58f", "source_sha256": "04efde297083102c20b5caf33f76d4e5638a8f6b50c3d7c5e9b15e889a91b227", "target_language": "c"}
// html_translate.go — portiert nach c
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/html_translate.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <ctype.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

typedef int (*docs_translate_fn)(
    void *ctx,
    const char *text,
    const char *src_lang,
    const char *tgt_lang,
    char **translated,
    char **error
);

typedef struct {
    docs_translate_fn translate;
    void *user_data;
} docsTranslator;

typedef struct {
    size_t start;
    size_t stop;
    char *value;
    size_t value_len;
} htmlReplacement;

typedef struct {
    char *data;
    size_t len;
    size_t cap;
} stringBuilder;

static int sb_reserve(stringBuilder *sb, size_t extra) {
    if (extra > (size_t)-1 - sb->len - 1) {
        return 0;
    }
    size_t need = sb->len + extra + 1;
    if (need <= sb->cap) {
        return 1;
    }
    size_t cap = sb->cap ? sb->cap : 64;
    while (cap < need) {
        if (cap > (size_t)-1 / 2) {
            cap = need;
            break;
        }
        cap *= 2;
    }
    char *p = (char *)realloc(sb->data, cap);
    if (!p) {
        return 0;
    }
    sb->data = p;
    sb->cap = cap;
    return 1;
}

static int sb_append_n(stringBuilder *sb, const char *s, size_t n) {
    if (!sb_reserve(sb, n)) {
        return 0;
    }
    if (n) {
        memcpy(sb->data + sb->len, s, n);
    }
    sb->len += n;
    sb->data[sb->len] = '\0';
    return 1;
}

static int sb_append(stringBuilder *sb, const char *s) {
    return sb_append_n(sb, s, strlen(s));
}

static char *sb_take(stringBuilder *sb) {
    if (!sb->data) {
        sb->data = (char *)malloc(1);
        if (!sb->data) {
            return NULL;
        }
        sb->data[0] = '\0';
    }
    char *result = sb->data;
    sb->data = NULL;
    sb->len = 0;
    sb->cap = 0;
    return result;
}

static char *copy_n(const char *s, size_t n) {
    char *p = (char *)malloc(n + 1);
    if (!p) {
        return NULL;
    }
    if (n) {
        memcpy(p, s, n);
    }
    p[n] = '\0';
    return p;
}

static int ascii_equal_nocase(const char *a, const char *b, size_t n) {
    for (size_t i = 0; i < n; i++) {
        if (tolower((unsigned char)a[i]) != tolower((unsigned char)b[i])) {
            return 0;
        }
    }
    return 1;
}

static int is_skip_tag(const char *tag, size_t len) {
    return (len == 4 && ascii_equal_nocase(tag, "code", 4)) ||
           (len == 3 && ascii_equal_nocase(tag, "pre", 3)) ||
           (len == 6 && ascii_equal_nocase(tag, "script", 6)) ||
           (len == 5 && ascii_equal_nocase(tag, "style", 5));
}

static int should_translate_html_text(int skip_depth, const char *text, size_t len) {
    if (skip_depth != 0) {
        return 0;
    }
    for (size_t i = 0; i < len; i++) {
        if (!isspace((unsigned char)text[i])) {
            return 1;
        }
    }
    return 0;
}

static int is_name_char(unsigned char c) {
    return isalnum(c) || c == '-' || c == '_' || c == ':';
}

/* Return the end offset of a complete tag, or zero if the input is not a tag. */
static size_t parse_tag(const char *s, size_t len, size_t pos,
                        size_t *name_start, size_t *name_len,
                        int *is_end, int *is_self_closing) {
    if (pos >= len || s[pos] != '<' || pos + 1 >= len) {
        return 0;
    }

    size_t i = pos + 1;
    *is_end = 0;
    *is_self_closing = 0;

    if (s[i] == '/') {
        *is_end = 1;
        i++;
    }
    if (i >= len || !isalpha((unsigned char)s[i])) {
        return 0;
    }

    *name_start = i;
    while (i < len && is_name_char((unsigned char)s[i])) {
        i++;
    }
    *name_len = i - *name_start;

    unsigned char quote = 0;
    for (; i < len; i++) {
        unsigned char c = (unsigned char)s[i];
        if (quote) {
            if (c == quote) {
                quote = 0;
            }
            continue;
        }
        if (c == '"' || c == '\'') {
            quote = c;
        } else if (c == '>') {
            size_t j = i;
            while (j > pos && isspace((unsigned char)s[j - 1])) {
                j--;
            }
            if (j > pos && s[j - 1] == '/') {
                *is_self_closing = 1;
            }
            return i + 1;
        }
    }
    return 0;
}

static size_t find_sequence(const char *s, size_t len, size_t from,
                            const char *needle, size_t needle_len,
                            int nocase) {
    if (needle_len == 0 || from > len || needle_len > len - from) {
        return (size_t)-1;
    }
    for (size_t i = from; i + needle_len <= len; i++) {
        if (nocase ? ascii_equal_nocase(s + i, needle, needle_len)
                   : memcmp(s + i, needle, needle_len) == 0) {
            return i;
        }
    }
    return (size_t)-1;
}

static int translate_html_block(void *ctx, docsTranslator translator,
                                const char *html_text, size_t html_len,
                                const char *src_lang, const char *tgt_lang,
                                char **result, char **error) {
    stringBuilder out = {0};
    size_t pos = 0;
    int skip_depth = 0;

    while (pos < html_len) {
        size_t token_start = pos;
        size_t token_end = pos;
        size_t name_start = 0;
        size_t name_len = 0;
        int is_end = 0;
        int is_self_closing = 0;
        int token_kind = 0; /* 1: start, 2: end, 3: self-closing, 4: other */

        if (html_text[pos] == '<' && pos + 1 < html_len) {
            if (pos + 4 <= html_len && memcmp(html_text + pos, "<!--", 4) == 0) {
                size_t found = find_sequence(html_text, html_len, pos + 4, "-->", 3, 0);
                token_end = found == (size_t)-1 ? html_len : found + 3;
                token_kind = 4;
            } else if (pos + 2 <= html_len && html_text[pos + 1] == '!') {
                size_t found = find_sequence(html_text, html_len, pos + 2, ">", 1, 0);
                token_end = found == (size_t)-1 ? html_len : found + 1;
                token_kind = 4;
            } else if (pos + 2 <= html_len && html_text[pos + 1] == '?') {
                size_t found = find_sequence(html_text, html_len, pos + 2, ">", 1, 0);
                token_end = found == (size_t)-1 ? html_len : found + 1;
                token_kind = 4;
            } else {
                token_end = parse_tag(html_text, html_len, pos, &name_start,
                                      &name_len, &is_end, &is_self_closing);
                if (token_end) {
                    token_kind = is_self_closing ? 3 : (is_end ? 2 : 1);
                }
            }
        }

        if (token_kind == 0) {
            token_end = pos + 1;
            while (token_end < html_len && html_text[token_end] != '<') {
                token_end++;
            }
            if (token_end == pos + 1 && html_text[pos] == '<' &&
                pos + 1 < html_len && !isalpha((unsigned char)html_text[pos + 1]) &&
                html_text[pos + 1] != '/' && html_text[pos + 1] != '!' &&
                html_text[pos + 1] != '?') {
                while (token_end < html_len && html_text[token_end] != '<') {
                    token_end++;
                }
            }
            if (token_end <= pos) {
                token_end = pos + 1;
            }

            size_t text_len = token_end - token_start;
            if (should_translate_html_text(skip_depth, html_text + token_start, text_len)) {
                char *piece = copy_n(html_text + token_start, text_len);
                char *translated = NULL;
                char *translate_error = NULL;
                if (!piece) {
                    free(out.data);
                    return 0;
                }
                int ok = translator.translate &&
                         translator.translate(ctx, piece, src_lang, tgt_lang,
                                              &translated, &translate_error);
                free(piece);
                if (!ok) {
                    free(out.data);
                    if (error) {
                        *error = translate_error ? translate_error : copy_n("translation failed", 18);
                    } else {
                        free(translate_error);
                    }
                    return 0;
                }
                if (translated) {
                    int appended = sb_append(&out, translated);
                    free(translated);
                    if (!appended) {
                        free(out.data);
                        return 0;
                    }
                }
            } else if (!sb_append_n(&out, html_text + token_start, text_len)) {
                free(out.data);
                return 0;
            }
        } else {
            if (!sb_append_n(&out, html_text + token_start, token_end - token_start)) {
                free(out.data);
                return 0;
            }
            if (token_kind == 1 && is_skip_tag(html_text + name_start, name_len)) {
                skip_depth++;
            } else if (token_kind == 2 &&
                       is_skip_tag(html_text + name_start, name_len) &&
                       skip_depth > 0) {
                skip_depth--;
            }
        }
        pos = token_end;
    }

    *result = sb_take(&out);
    if (!*result) {
        return 0;
    }
    return 1;
}

static int is_blank_line(const char *s, size_t start, size_t end) {
    for (size_t i = start; i < end; i++) {
        if (s[i] != '\r' && s[i] != '\n' && !isspace((unsigned char)s[i])) {
            return 0;
        }
    }
    return 1;
}

static size_t line_content_end(const char *s, size_t start, size_t end) {
    while (end > start && (s[end - 1] == '\n' || s[end - 1] == '\r')) {
        end--;
    }
    return end;
}

static int tag_name_is(const char *s, size_t start, size_t len, const char *name) {
    return strlen(name) == len && ascii_equal_nocase(s + start, name, len);
}

static int is_type6_tag(const char *s, size_t start, size_t len) {
    static const char *const names[] = {
        "address", "article", "aside", "base", "basefont", "blockquote",
        "body", "caption", "center", "col", "colgroup", "dd", "details",
        "dialog", "dir", "div", "dl", "dt", "fieldset", "figcaption",
        "figure", "footer", "form", "frame", "frameset", "h1", "h2",
        "h3", "h4", "h5", "h6", "head", "header", "hr", "html", "iframe",
        "legend", "li", "link", "main", "menu", "menuitem", "nav",
        "noframes", "ol", "optgroup", "option", "p", "param", "search",
        "section", "summary", "table", "tbody", "td", "tfoot", "th",
        "thead", "title", "tr", "track", "ul"
    };
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
        if (tag_name_is(s, start, len, names[i])) {
            return 1;
        }
    }
    return 0;
}

static int is_type1_tag(const char *s, size_t start, size_t len) {
    return tag_name_is(s, start, len, "script") ||
           tag_name_is(s, start, len, "pre") ||
           tag_name_is(s, start, len, "style") ||
           tag_name_is(s, start, len, "textarea");
}

static int starts_type4(const char *s, size_t pos, size_t end) {
    if (pos + 2 >= end || s[pos] != '<' || s[pos + 1] != '!') {
        return 0;
    }
    return s[pos + 2] >= 'A' && s[pos + 2] <= 'Z';
}

static int complete_html_tag(const char *s, size_t pos, size_t end,
                             size_t *name_start, size_t *name_len,
                             int *is_end) {
    int self_closing = 0;
    size_t tag_end = parse_tag(s, end, pos, name_start, name_len, is_end,
                               &self_closing);
    return tag_end != 0;
}

static size_t find_line_terminator(const char *s, size_t line_start,
                                   size_t content_end, const char *needle,
                                   size_t needle_len, int nocase) {
    return find_sequence(s, content_end, line_start, needle, needle_len, nocase);
}

/* Find the CommonMark-style HTML block beginning on the given line. */
static int find_html_block(const char *s,
                           const size_t *starts, const size_t *ends,
                           size_t line_count, size_t line,
                           int in_paragraph, size_t *block_start,
                           size_t *block_stop, size_t *last_line) {
    size_t start = starts[line];
    size_t content_end = line_content_end(s, start, ends[line]);
    size_t p = start;
    while (p < content_end && p - start < 4 && s[p] == ' ') {
        p++;
    }
    if (p - start > 3 || p >= content_end || s[p] != '<') {
        return 0;
    }

    int type = 0;
    size_t name_start = 0;
    size_t name_len = 0;
    int is_end = 0;
    size_t parsed_end = 0;

    if (p + 4 <= content_end && memcmp(s + p, "<!--", 4) == 0) {
        type = 2;
    } else if (p + 2 <= content_end && s[p + 1] == '?') {
        type = 3;
    } else if (p + 9 <= content_end && ascii_equal_nocase(s + p, "<![CDATA[", 9)) {
        type = 5;
    } else if (starts_type4(s, p, content_end)) {
        type = 4;
    } else if ((parsed_end = parse_tag(s, content_end, p, &name_start,
                                       &name_len, &is_end, &(int){0})) != 0 &&
               !is_end && is_type1_tag(s, name_start, name_len)) {
        type = 1;
    } else if (complete_html_tag(s, p, content_end, &name_start, &name_len,
                                 &is_end)) {
        if (is_type6_tag(s, name_start, name_len)) {
            type = 6;
        } else if (!in_paragraph) {
            type = 7;
        }
    }

    if (!type) {
        return 0;
    }

    size_t end_line = line;
    if (type == 1) {
        const char *tag_name = s + name_start;
        size_t close_len = name_len + 3;
        char *closing = (char *)malloc(close_len + 1);
        if (!closing) {
            return 0;
        }
        closing[0] = '<';
        closing[1] = '/';
        for (size_t i = 0; i < name_len; i++) {
            closing[i + 2] = (char)tolower((unsigned char)tag_name[i]);
        }
        closing[name_len + 2] = '>';
        closing[name_len + 3] = '\0';

        int found_close = 0;
        for (size_t i = line; i < line_count; i++) {
            size_t ce = line_content_end(s, starts[i], ends[i]);
            if (find_line_terminator(s, starts[i], ce, closing, close_len, 1) != (size_t)-1) {
                end_line = i;
                found_close = 1;
                break;
            }
        }
        free(closing);
        if (!found_close) {
            end_line = line_count - 1;
        }
    } else if (type == 2 || type == 3 || type == 4 || type == 5) {
        const char *needle = type == 2 ? "-->" :
                             type == 3 ? "?>" :
                             type == 4 ? ">" : "]]>";
        size_t needle_len = strlen(needle);
        int found_end = 0;
        for (size_t i = line; i < line_count; i++) {
            size_t ce = line_content_end(s, starts[i], ends[i]);
            if (find_line_terminator(s, starts[i], ce, needle, needle_len, 0) != (size_t)-1) {
                end_line = i;
                found_end = 1;
                break;
            }
        }
        if (!found_end) {
            end_line = line_count - 1;
        }
    } else {
        end_line = line;
        while (end_line + 1 < line_count &&
               !is_blank_line(s, starts[end_line + 1], ends[end_line + 1])) {
            end_line++;
        }
    }

    *block_start = start;
    *block_stop = ends[end_line];
    *last_line = end_line;
    return *block_stop > *block_start;
}

static int append_replacement(htmlReplacement **items, size_t *count,
                              size_t *capacity, size_t start, size_t stop,
                              char *value, size_t value_len) {
    if (*count == *capacity) {
        size_t new_capacity = *capacity ? *capacity * 2 : 8;
        if (new_capacity < *capacity ||
            new_capacity > (size_t)-1 / sizeof(htmlReplacement)) {
            return 0;
        }
        htmlReplacement *p = (htmlReplacement *)realloc(
            *items, new_capacity * sizeof(htmlReplacement));
        if (!p) {
            return 0;
        }
        *items = p;
        *capacity = new_capacity;
    }
    (*items)[*count].start = start;
    (*items)[*count].stop = stop;
    (*items)[*count].value = value;
    (*items)[*count].value_len = value_len;
    (*count)++;
    return 1;
}

static int replacement_compare(const void *a, const void *b) {
    const htmlReplacement *ra = (const htmlReplacement *)a;
    const htmlReplacement *rb = (const htmlReplacement *)b;
    if (ra->start < rb->start) return -1;
    if (ra->start > rb->start) return 1;
    return 0;
}

static int is_fence_line(const char *s, size_t start, size_t end,
                         char *fence_char, size_t *fence_len) {
    size_t ce = line_content_end(s, start, end);
    size_t p = start;
    while (p < ce && p - start < 4 && s[p] == ' ') {
        p++;
    }
    if (p - start > 3 || p >= ce || (s[p] != '`' && s[p] != '~')) {
        return 0;
    }
    char c = s[p];
    size_t q = p;
    while (q < ce && s[q] == c) {
        q++;
    }
    if (q - p < 3) {
        return 0;
    }
    *fence_char = c;
    *fence_len = q - p;
    return 1;
}

static int is_fence_close(const char *s, size_t start, size_t end,
                          char fence_char, size_t fence_len) {
    size_t ce = line_content_end(s, start, end);
    size_t p = start;
    while (p < ce && p - start < 4 && s[p] == ' ') {
        p++;
    }
    if (p - start > 3) {
        return 0;
    }
    size_t q = p;
    while (q < ce && s[q] == fence_char) {
        q++;
    }
    if (q - p < fence_len) {
        return 0;
    }
    while (q < ce) {
        if (!isspace((unsigned char)s[q])) {
            return 0;
        }
        q++;
    }
    return 1;
}

static int translateHTMLBlocks(void *ctx, docsTranslator translator,
                               const char *body, const char *src_lang,
                               const char *tgt_lang, char **translated_body,
                               char **error) {
    if (translated_body) {
        *translated_body = NULL;
    }
    if (error) {
        *error = NULL;
    }
    if (!body || !translated_body) {
        if (error) {
            *error = copy_n("invalid argument", 16);
        }
        return 0;
    }

    size_t body_len = strlen(body);
    size_t line_capacity = 16;
    size_t line_count = 0;
    size_t *starts = (size_t *)malloc(line_capacity * sizeof(size_t));
    size_t *ends = (size_t *)malloc(line_capacity * sizeof(size_t));
    if (!starts || !ends) {
        free(starts);
        free(ends);
        if (error) *error = copy_n("out of memory", 13);
        return 0;
    }

    size_t pos = 0;
    while (pos < body_len) {
        size_t line_start = pos;
        while (pos < body_len && body[pos] != '\n') {
            pos++;
        }
        if (pos < body_len) {
            pos++;
        }
        if (line_count == line_capacity) {
            size_t new_capacity = line_capacity * 2;
            size_t *new_starts = (size_t *)realloc(starts, new_capacity * sizeof(size_t));
            if (!new_starts) {
                free(starts);
                free(ends);
                if (error) *error = copy_n("out of memory", 13);
                return 0;
            }
            starts = new_starts;
            size_t *new_ends = (size_t *)realloc(ends, new_capacity * sizeof(size_t));
            if (!new_ends) {
                free(starts);
                free(ends);
                if (error) *error = copy_n("out of memory", 13);
                return 0;
            }
            ends = new_ends;
            line_capacity = new_capacity;
        }
        starts[line_count] = line_start;
        ends[line_count] = pos;
        line_count++;
    }

    htmlReplacement *replacements = NULL;
    size_t replacement_count = 0;
    size_t replacement_capacity = 0;
    int in_paragraph = 0;
    char fence_char = 0;
    size_t fence_len = 0;

    for (size_t line = 0; line < line_count;) {
        size_t ce = line_content_end(body, starts[line], ends[line]);
        char found_fence_char = 0;
        size_t found_fence_len = 0;

        if (fence_char) {
            if (is_fence_close(body, starts[line], ends[line], fence_char, fence_len)) {
                fence_char = 0;
                fence_len = 0;
            }
            in_paragraph = 0;
            line++;
            continue;
        }
        if (is_fence_line(body, starts[line], ends[line],
                          &found_fence_char, &found_fence_len)) {
            fence_char = found_fence_char;
            fence_len = found_fence_len;
            in_paragraph = 0;
            line++;
            continue;
        }

        size_t block_start = 0;
        size_t block_stop = 0;
        size_t last_line = line;
        if (!is_blank_line(body, starts[line], ends[line]) &&
            find_html_block(body, starts, ends, line_count, line, in_paragraph,
                            &block_start, &block_stop, &last_line)) {
            char *html_result = NULL;
            char *translate_error = NULL;
            if (!translate_html_block(ctx, translator, body + block_start,
                                      block_stop - block_start, src_lang,
                                      tgt_lang, &html_result, &translate_error)) {
                for (size_t i = 0; i < replacement_count; i++) {
                    free(replacements[i].value);
                }
                free(replacements);
                free(starts);
                free(ends);
                if (error) {
                    *error = translate_error ? translate_error : copy_n("translation failed", 18);
                } else {
                    free(translate_error);
                }
                return 0;
            }

            size_t html_len = strlen(html_result);
            if (!append_replacement(&replacements, &replacement_count,
                                    &replacement_capacity, block_start,
                                    block_stop, html_result, html_len)) {
                free(html_result);
                for (size_t i = 0; i < replacement_count; i++) {
                    free(replacements[i].value);
                }
                free(replacements);
                free(starts);
                free(ends);
                if (error) *error = copy_n("out of memory", 13);
                return 0;
            }
            line = last_line + 1;
            in_paragraph = 0;
            continue;
        }

        if (is_blank_line(body, starts[line], ends[line])) {
            in_paragraph = 0;
        } else {
            size_t p = starts[line];
            while (p < ce && p - starts[line] < 4 && body[p] == ' ') {
                p++;
            }
            if (p < ce && body[p] == '#') {
                in_paragraph = 0;
            } else if (p < ce && (body[p] == '>' || body[p] == '-' ||
                                  body[p] == '+' || body[p] == '*')) {
                in_paragraph = 0;
            } else {
                in_paragraph = 1;
            }
        }
        line++;
    }

    free(starts);
    free(ends);

    if (replacement_count == 0) {
        free(replacements);
        *translated_body = copy_n(body, body_len);
        if (!*translated_body) {
            if (error) *error = copy_n("out of memory", 13);
            return 0;
        }
        return 1;
    }

    qsort(replacements, replacement_count, sizeof(htmlReplacement),
          replacement_compare);

    stringBuilder out = {0};
    size_t last = 0;
    for (size_t i = 0; i < replacement_count; i++) {
        htmlReplacement *rep = &replacements[i];
        if (rep->start < last || rep->stop > body_len) {
            continue;
        }
        if (!sb_append_n(&out, body + last, rep->start - last) ||
            !sb_append_n(&out, rep->value, rep->value_len)) {
            free(out.data);
            for (size_t j = 0; j < replacement_count; j++) {
                free(replacements[j].value);
            }
            free(replacements);
            if (error) *error = copy_n("out of memory", 13);
            return 0;
        }
        last = rep->stop;
    }
    if (!sb_append_n(&out, body + last, body_len - last)) {
        free(out.data);
        for (size_t j = 0; j < replacement_count; j++) {
            free(replacements[j].value);
        }
        free(replacements);
        if (error) *error = copy_n("out of memory", 13);
        return 0;
    }

    for (size_t i = 0; i < replacement_count; i++) {
        free(replacements[i].value);
    }
    free(replacements);
    *translated_body = sb_take(&out);
    if (!*translated_body) {
        if (error) *error = copy_n("out of memory", 13);
        return 0;
    }
    return 1;
}
