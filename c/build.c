// abstraction-provenance: {"artifact_sha256": "89d0276915cdbc98b2aaab8285c0b3bb5522f1a481275802f1817fcb3788f69b", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "c"}
// build.mjs — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Function to read entire file into memory
char* read_file(const char* filename) {
    FILE* file = fopen(filename, "rb");
    if (!file) {
        perror("Failed to open file");
        return NULL;
    }
    
    // Get file size
    fseek(file, 0, SEEK_END);
    long file_size = ftell(file);
    rewind(file);
    
    // Allocate memory for file contents
    char* buffer = malloc(file_size + 1);
    if (!buffer) {
        fclose(file);
        return NULL;
    }
    
    // Read file contents
    size_t bytes_read = fread(buffer, 1, file_size, file);
    buffer[bytes_read] = '\0';
    
    fclose(file);
    return buffer;
}

// Function to escape HTML special characters
char* escape_html(const char* text) {
    if (!text) return NULL;
    
    // Calculate required buffer size (worst case: every character gets replaced)
    size_t len = strlen(text);
    char* escaped = malloc(len * 6 + 1); // &quot; is 6 chars
    if (!escaped) return NULL;
    
    char* out = escaped;
    const char* in = text;
    
    while (*in) {
        switch (*in) {
            case '&':
                strcpy(out, "&amp;");
                out += 5;
                break;
            case '<':
                strcpy(out, "&lt;");
                out += 4;
                break;
            case '>':
                strcpy(out, "&gt;");
                out += 4;
                break;
            case '"':
                strcpy(out, "&quot;");
                out += 6;
                break;
            case '\'':
                strcpy(out, "&#39;");
                out += 5;
                break;
            default:
                *out++ = *in;
                break;
        }
        in++;
    }
    *out = '\0';
    
    return escaped;
}

int main() {
    // Read README.md
    char* readme = read_file("README.md");
    if (!readme) {
        fprintf(stderr, "Failed to read README.md\n");
        return 1;
    }
    
    // Escape the readme content
    char* escaped_readme = escape_html(readme);
    if (!escaped_readme) {
        free(readme);
        fprintf(stderr, "Failed to escape HTML\n");
        return 1;
    }
    
    // Create HTML content
    const char* html_template = 
        "<!doctype html>\n"
        "<html lang=\"de\">\n"
        "<head>\n"
        "  <meta charset=\"utf-8\">\n"
        "  <meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">\n"
        "  <title>OpenClaw · Gateway 1</title>\n"
        "  <style>\n"
        "    body{font:16px/1.6 system-ui,sans-serif;background:#0b1422;color:#e9eef7;margin:0}\n"
        "    main{max-width:1000px;margin:auto;padding:2rem}\n"
        "    nav{display:flex;gap:1rem;flex-wrap:wrap}\n"
        "    a{color:#8ee6da}\n"
        "    pre{white-space:pre-wrap;overflow-wrap:anywhere;font:inherit;background:#142238;border:1px solid #304158;border-radius:8px;padding:1.5rem}\n"
        "  </style>\n"
        "</head>\n"
        "<body><main>\n"
        "  <h1>OpenClaw · Gateway 1</h1>\n"
        "  <nav aria-label=\"Branches\">\n"
        "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/main\">main</a>\n"
        "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/gateway1\">gateway1</a>\n"
        "    <a href=\"https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions\">gateway1-abstractions</a>\n"
        "  </nav>\n"
        "  <h2>README</h2><pre>%s</pre>\n"
        "</main></body></html>";
    
    // Calculate required buffer size and allocate
    size_t html_size = strlen(html_template) + strlen(escaped_readme) + 1;
    char* html = malloc(html_size);
    if (!html) {
        free(readme);
        free(escaped_readme);
        fprintf(stderr, "Failed to allocate memory for HTML\n");
        return 1;
    }
    
    // Generate final HTML
    sprintf(html, html_template, escaped_readme);
    
    // Create dist directory (equivalent to mkdir with recursive: true)
    #ifdef _WIN32
        system("mkdir dist 2>nul");
    #else
        system("mkdir -p dist");
    #endif
    
    // Write HTML to file
    FILE* output_file = fopen("dist/index.html", "wb");
    if (!output_file) {
        perror("Failed to create dist/index.html");
        free(readme);
        free(escaped_readme);
        free(html);
        return 1;
    }
    
    fwrite(html, 1, strlen(html), output_file);
    fclose(output_file);
    
    // Cleanup
    free(readme);
    free(escaped_readme);
    free(html);
    
    return 0;
}
