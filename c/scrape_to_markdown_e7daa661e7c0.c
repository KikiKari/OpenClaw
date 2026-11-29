// abstraction-provenance: {"artifact_sha256": "97f9261dddc3f29a5781d954f60eddc6028f6f840e69547f77d6f3b0e3231f85", "source_sha256": "f76d25200d74ebc530580d7a7afb24c88ee8981f06c4d1734500f4cc830c4fe9", "target_language": "c"}
// scrape_to_markdown.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/web-markdown-scraper/scripts/scrape_to_markdown.py
// auch in: OpenClaw@gateway2:skills/web-markdown-scraper/scripts/scrape_to_markdown.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <sys/stat.h>
#include <unistd.h>
#include <dirent.h>
#include <regex.h>
#include <json-c/json.h>

#define MAX_URLS 1000
#define MAX_URL_LENGTH 2048
#define MAX_PATH_LENGTH 4096
#define MAX_BUFFER_SIZE 65536
#define MAX_TITLE_LENGTH 512
#define MAX_FILENAME_LENGTH 256
#define MAX_SELECTOR_LENGTH 256
#define MAX_ERROR_LENGTH 1024

typedef struct {
    char url[MAX_URL_LENGTH];
    int ok;
    char title[MAX_TITLE_LENGTH];
    int status;
    char selector_used[MAX_SELECTOR_LENGTH];
    char backend[MAX_SELECTOR_LENGTH];
    char markdown[MAX_BUFFER_SIZE];
    char preview[1201];
    char output_markdown_file[MAX_PATH_LENGTH];
    char error[MAX_ERROR_LENGTH];
} ResultItem;

// Forward declarations
void to_str(const char* input, char* output, size_t max_len);
void slugify(char* text, size_t max_len);
void extract_title(const char* html, char* title, size_t max_len);
void html_to_markdown(const char* html, char* markdown, size_t max_len, int preserve_links, int body_width);
void load_urls(char* urls[], int* count, char* url_args[], int num_args, const char* url_file);
int validate_url(const char* url);
void ensure_directory_exists(const char* path);
void write_file(const char* path, const char* content, size_t content_len);
void write_json_results(const char* path, struct json_object* results_array, int total, int success_count, int failure_count);
void free_urls(char* urls[], int count);

// Simple string replacement function
char* str_replace(const char* str, const char* old, const char* new) {
    static char buffer[MAX_BUFFER_SIZE];
    const char* pos = strstr(str, old);
    if (pos == NULL) {
        strncpy(buffer, str, sizeof(buffer) - 1);
        buffer[sizeof(buffer) - 1] = '\0';
        return buffer;
    }
    
    size_t old_len = strlen(old);
    size_t new_len = strlen(new);
    size_t str_len = strlen(str);
    size_t buffer_len = str_len - old_len + new_len + 1;
    
    if (buffer_len >= sizeof(buffer)) {
        buffer_len = sizeof(buffer) - 1;
    }
    
    size_t prefix_len = pos - str;
    memcpy(buffer, str, prefix_len);
    memcpy(buffer + prefix_len, new, new_len);
    memcpy(buffer + prefix_len + new_len, pos + old_len, str_len - prefix_len - old_len);
    buffer[buffer_len - 1] = '\0';
    
    return buffer;
}

// Extract domain from URL
void extract_domain(const char* url, char* domain, size_t max_len) {
    const char* start = strstr(url, "://");
    if (start) {
        start += 3;
    } else {
        start = url;
    }
    
    const char* end = strchr(start, '/');
    if (!end) {
        end = url + strlen(url);
    }
    
    size_t len = end - start;
    if (len >= max_len) {
        len = max_len - 1;
    }
    
    memcpy(domain, start, len);
    domain[len] = '\0';
}

// Extract path from URL for filename
void extract_path_component(const char* url, char* path, size_t max_len) {
    const char* start = strstr(url, "://");
    if (start) {
        start += 3;
        const char* slash = strchr(start, '/');
        if (slash) {
            start = slash + 1;
        } else {
            start = "";
        }
    }
    
    const char* query = strchr(start, '?');
    const char* fragment = strchr(start, '#');
    const char* end = url + strlen(url);
    
    if (query && query < end) {
        end = query;
    }
    if (fragment && fragment < end) {
        end = fragment;
    }
    
    size_t len = end - start;
    if (len >= max_len) {
        len = max_len - 1;
    }
    
    if (len == 0) {
        strncpy(path, "index", max_len - 1);
        path[max_len - 1] = '\0';
        return;
    }
    
    memcpy(path, start, len);
    path[len] = '\0';
    
    // Replace invalid filename characters
    for (size_t i = 0; i < len && path[i]; i++) {
        if (path[i] == '/' || path[i] == '\\' || path[i] == ':' || path[i] == '*' || 
            path[i] == '?' || path[i] == '"' || path[i] == '<' || path[i] == '>' || 
            path[i] == '|' || path[i] == ' ') {
            path[i] = '-';
        }
    }
}

// Simulate fetcher functionality (placeholder)
// In a real implementation, you would integrate with a web scraping library
int fetch_page(const char* url, char* html_output, size_t max_html_size, int js, const char* wait_selector, int timeout, const char* automatch_domain, char* backend, size_t backend_size) {
    // This is a placeholder - in reality you would use libcurl or similar
    // For demonstration, we'll just create a mock response
    snprintf(backend, backend_size, "mock.fetcher.get");
    
    // Create a mock HTML response
    snprintf(html_output, max_html_size, 
        "<html><head><title>Mock Page for %s</title></head>"
        "<body><article><h1>Content from %s</h1>"
        "<p>This is mock content for demonstration purposes.</p>"
        "<p>Actual implementation would use a real web scraping library.</p>"
        "</article></body></html>", url, url);
    
    return 200;  // Return mock status code
}

// Pick main HTML content (simplified)
void pick_main_html(const char* full_html, char* main_html, size_t max_size, const char* preferred_selector) {
    // In a real implementation, you would use an HTML parser like Gumbo or libxml2
    // For now, we'll just return the full HTML
    if (preferred_selector && strlen(preferred_selector) > 0) {
        // If a selector is specified, in reality you would parse HTML and select
        // For now, just use full HTML
        strncpy(main_html, full_html, max_size - 1);
        main_html[max_size - 1] = '\0';
    } else {
        // Look for article or main content
        // This is very simplified - a real implementation would use an HTML parser
        const char* start = strstr(full_html, "<article");
        if (!start) start = strstr(full_html, "<main");
        if (!start) start = strstr(full_html, "<div role=\"main\"");
        if (!start) start = strstr(full_html, "<body");
        
        if (start) {
            start = strstr(start, ">");
            if (start) {
                start++;
                const char* end = NULL;
                if (strstr(start, "</article>")) end = strstr(start, "</article>") + 10;
                else if (strstr(start, "</main>")) end = strstr(start, "</main>") + 7;
                else if (strstr(start, "</div>")) end = strstr(start, "</div>") + 6;
                else if (strstr(start, "</body>")) end = strstr(start, "</body>") + 7;
                
                if (end && (end - start) < max_size) {
                    size_t len = end - start;
                    memcpy(main_html, start, len);
                    main_html[len] = '\0';
                    return;
                }
            }
        }
        
        // Fallback to full HTML
        strncpy(main_html, full_html, max_size - 1);
        main_html[max_size - 1] = '\0';
    }
}

int main(int argc, char* argv[]) {
    // Default values
    char* url_args[MAX_URLS];
    int num_url_args = 0;
    char url_file[MAX_PATH_LENGTH] = {0};
    char selector[MAX_SELECTOR_LENGTH] = {0};
    int js = 0;
    char wait_selector[MAX_SELECTOR_LENGTH] = {0};
    int preserve_links = 0;
    int body_width = 0;
    int timeout = 30;
    char output_dir[MAX_PATH_LENGTH] = "outputs";
    char automatch_domain[MAX_URL_LENGTH] = {0};
    
    // Parse command line arguments
    int i;
    for (i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--url") == 0 && i + 1 < argc) {
            if (num_url_args < MAX_URLS) {
                url_args[num_url_args++] = argv[++i];
            }
        } else if (strcmp(argv[i], "--url-file") == 0 && i + 1 < argc) {
            strncpy(url_file, argv[++i], sizeof(url_file) - 1);
        } else if (strcmp(argv[i], "--selector") == 0 && i + 1 < argc) {
            strncpy(selector, argv[++i], sizeof(selector) - 1);
        } else if (strcmp(argv[i], "--js") == 0) {
            js = 1;
        } else if (strcmp(argv[i], "--wait-selector") == 0 && i + 1 < argc) {
            strncpy(wait_selector, argv[++i], sizeof(wait_selector) - 1);
        } else if (strcmp(argv[i], "--preserve-links") == 0) {
            preserve_links = 1;
        } else if (strcmp(argv[i], "--body-width") == 0 && i + 1 < argc) {
            body_width = atoi(argv[++i]);
            i++;
        } else if (strcmp(argv[i], "--timeout") == 0 && i + 1 < argc) {
            timeout = atoi(argv[++i]);
            i++;
        } else if (strcmp(argv[i], "--output-dir") == 0 && i + 1 < argc) {
            strncpy(output_dir, argv[++i], sizeof(output_dir) - 1);
        } else if (strcmp(argv[i], "--automatch-domain") == 0 && i + 1 < argc) {
            strncpy(automatch_domain, argv[++i], sizeof(automatch_domain) - 1);
            i++;
        }
    }
    
    // Load URLs
    char* urls[MAX_URLS];
    int url_count = 0;
    load_urls(urls, &url_count, url_args, num_url_args, url_file);
    
    if (url_count == 0) {
        struct json_object* error_obj = json_object_new_object();
        json_object_object_add(error_obj, "ok", json_object_new_boolean(0));
        json_object_object_add(error_obj, "error", json_object_new_string("No URLs provided"));
        printf("%s\n", json_object_to_json_string_ext(error_obj, JSON_C_TO_STRING_PLAIN));
        json_object_put(error_obj);
        return 1;
    }
    
    // Validate URLs
    for (i = 0; i < url_count; i++) {
        if (!validate_url(urls[i])) {
            struct json_object* error_obj = json_object_new_object();
            json_object_object_add(error_obj, "ok", json_object_new_boolean(0));
            char error_msg[MAX_ERROR_LENGTH];
            snprintf(error_msg, sizeof(error_msg), "Invalid URL: %s", urls[i]);
            json_object_object_add(error_obj, "error", json_object_new_string(error_msg));
            printf("%s\n", json_object_to_json_string_ext(error_obj, JSON_C_TO_STRING_PLAIN));
            json_object_put(error_obj);
            free_urls(urls, url_count);
            return 1;
        }
    }
    
    // Create output directory
    ensure_directory_exists(output_dir);
    
    // Process each URL
    struct json_object* results_array = json_object_new_array();
    ResultItem* results = malloc(url_count * sizeof(ResultItem));
    int success_count = 0;
    int failure_count = 0;
    
    for (i = 0; i < url_count; i++) {
        ResultItem item = {0};
        strncpy(item.url, urls[i], sizeof(item.url) - 1);
        item.ok = 0;
        item.status = 0;
        item.selector_used[0] = '\0';
        item.backend[0] = '\0';
        item.markdown[0] = '\0';
        item.preview[0] = '\0';
        item.output_markdown_file[0] = '\0';
        item.error[0] = '\0';
        
        char html[MAX_BUFFER_SIZE] = {0};
        char main_html[MAX_BUFFER_SIZE] = {0};
        char backend[MAX_SELECTOR_LENGTH] = {0};
        
        // Fetch page
        int status_code = fetch_page(urls[i], html, sizeof(html), js, wait_selector, timeout, automatch_domain, backend, sizeof(backend));
        
        if (strlen(html) == 0) {
            snprintf(item.error, sizeof(item.error), "No HTML content fetched");
        } else {
            // Pick main HTML content
            pick_main_html(html, main_html, sizeof(main_html), selector);
            
            if (strlen(main_html) == 0) {
                snprintf(item.error, sizeof(item.error), "No HTML content extracted from page");
            } else {
                // Extract title
                extract_title(main_html, item.title, sizeof(item.title));
                if (strlen(item.title) == 0) {
                    extract_domain(urls[i], item.title, sizeof(item.title));
                }
                
                // Convert to markdown
                html_to_markdown(main_html, item.markdown, sizeof(item.markdown), preserve_links, body_width);
                
                // Create filename
                char domain[MAX_FILENAME_LENGTH] = {0};
                char path_component[MAX_FILENAME_LENGTH] = {0};
                extract_domain(urls[i], domain, sizeof(domain));
                
                char title_slug[MAX_FILENAME_LENGTH] = {0};
                strncpy(title_slug, item.title, sizeof(title_slug) - 1);
                slugify(title_slug, sizeof(title_slug));
                
                char filename[MAX_FILENAME_LENGTH] = {0};
                snprintf(filename, sizeof(filename), "%s-%s.md", domain, title_slug);
                slugify(filename, sizeof(filename));
                
                // Ensure filename is not empty
                if (strlen(filename) == 0) {
                    strcpy(filename, "page.md");
                }
                
                // Create output path
                char output_path[MAX_PATH_LENGTH] = {0};
                snprintf(output_path, sizeof(output_path), "%s/%s", output_dir, filename);
                
                // Write markdown file
                write_file(output_path, item.markdown, strlen(item.markdown));
                
                // Set result properties
                strncpy(item.selector_used, selector, sizeof(item.selector_used) - 1);
                strncpy(item.backend, backend, sizeof(item.backend) - 1);
                item.status = status_code;
                strncpy(item.output_markdown_file, output_path, sizeof(item.output_markdown_file) - 1);
                
                // Create preview
                size_t preview_len = strlen(item.markdown) > 1200 ? 1200 : strlen(item.markdown);
                memcpy(item.preview, item.markdown, preview_len);
                item.preview[preview_len] = '\0';
                
                item.ok = 1;
                success_count++;
            }
        }
        
        if (!item.ok) {
            failure_count++;
            // Add error to item
            if (strlen(item.error) == 0) {
                snprintf(item.error, sizeof(item.error), "Unknown error processing URL");
            }
        }
        
        results[i] = item;
        
        // Add to JSON array
        struct json_object* item_obj = json_object_new_object();
        json_object_object_add(item_obj, "url", json_object_new_string(item.url));
        json_object_object_add(item_obj, "ok", json_object_new_boolean(item.ok));
        json_object_object_add(item_obj, "title", json_object_new_string(item.title));
        json_object_object_add(item_obj, "status", json_object_new_int(item.status));
        json_object_object_add(item_obj, "selector_used", json_object_new_string(item.selector_used));
        json_object_object_add(item_obj, "backend", json_object_new_string(item.backend));
        json_object_object_add(item_obj, "markdown", json_object_new_string(item.markdown));
        json_object_object_add(item_obj, "preview", json_object_new_string(item.preview));
        json_object_object_add(item_obj, "output_markdown_file", json_object_new_string(item.output_markdown_file));
        if (!item.ok) {
            json_object_object_add(item_obj, "error", json_object_new_string(item.error));
        }
        json_object_array_add(results_array, item_obj);
    }
    
    // Write index.json
    char index_path[MAX_PATH_LENGTH];
    snprintf(index_path, sizeof(index_path), "%s/index.json", output_dir);
    write_json_results(index_path, results_array, url_count, success_count, failure_count);
    
    // Output final JSON
    struct json_object* final_obj = json_object_new_object();
    json_object_object_add(final_obj, "ok", json_object_new_boolean(success_count > 0));
    json_object_object_add(final_obj, "count", json_object_new_int(url_count));
    json_object_object_add(final_obj, "success_count", json_object_new_int(success_count));
    json_object_object_add(final_obj, "failure_count", json_object_new_int(failure_count));
    json_object_object_add(final_obj, "output_index_file", json_object_new_string(index_path));
    json_object_object_add(final_obj, "results", json_object_get(results_array));
    
    printf("%s\n", json_object_to_json_string_ext(final_obj, JSON_C_TO_STRING_PLAIN));
    
    // Cleanup
    json_object_put(final_obj);
    json_object_put(results_array);
    free_urls(urls, url_count);
    free(results);
    
    return 0;
}

void to_str(const char* input, char* output, size_t max_len) {
    if (input == NULL) {
        output[0] = '\0';
        return;
    }
    strncpy(output, input, max_len - 1);
    output[max_len - 1] = '\0';
}

void slugify(char* text, size_t max_len) {
    // Convert to lowercase and remove invalid characters
    size_t len = strlen(text);
    size_t write_pos = 0;
    
    for (size_t i = 0; i < len && write_pos < max_len - 1; i++) {
        char c = text[i];
        if (isalnum(c)) {
            text[write_pos++] = tolower(c);
        } else if (c == ' ' || c == '-' || c == '_') {
            if (write_pos == 0 || text[write_pos - 1] != '-') {
                text[write_pos++] = '-';
            }
        }
    }
    
    // Remove trailing hyphens
    while (write_pos > 0 && text[write_pos - 1] == '-') {
        write_pos--;
    }
    
    text[write_pos] = '\0';
    
    // If empty, use default
    if (write_pos == 0 && max_len > 5) {
        strcpy(text, "page");
    }
}

void extract_title(const char* html, char* title, size_t max_len) {
    title[0] = '\0';
    
    // Find title tag
    const char* start = strcasestr(html, "<title");
    if (!start) return;
    
    start = strchr(start, '>');
    if (!start) return;
    start++;
    
    const char* end = strcasestr(start, "</title>");
    if (!end) return;
    
    size_t len = end - start;
    if (len >= max_len) {
        len = max_len - 1;
    }
    
    // Copy title and remove HTML tags
    char temp[512];
    memcpy(temp, start, len);
    temp[len] = '\0';
    
    // Remove HTML tags from title
    char* dst = title;
    int in_tag = 0;
    size_t title_len = 0;
    
    for (size_t i = 0; temp[i] && title_len < max_len - 1; i++) {
        if (temp[i] == '<') {
            in_tag = 1;
        } else if (temp[i] == '>' && in_tag) {
            in_tag = 0;
            if (title_len > 0 && title[title_len - 1] != ' ') {
                title[title_len++] = ' ';
            }
        } else if (!in_tag) {
            if (temp[i] == '\n' || temp[i] == '\r' || temp[i] == '\t') {
                if (title_len > 0 && title[title_len - 1] != ' ') {
                    title[title_len++] = ' ';
                }
            } else if (temp[i] != ' ' || (title_len > 0 && title[title_len - 1] != ' ')) {
                title[title_len++] = temp[i];
            }
        }
    }
    
    // Trim whitespace
    while (title_len > 0 && (title[title_len - 1] == ' ')) {
        title_len--;
    }
    title[title_len] = '\0';
}

void html_to_markdown(const char* html, char* markdown, size_t max_len, int preserve_links, int body_width) {
    // This is a very simplified HTML to Markdown converter
    // In a real implementation, you would use a proper library
    
    if (!html || !markdown) {
        if (markdown) markdown[0] = '\0';
        return;
    }
    
    // Start with a copy of the HTML
    char temp[MAX_BUFFER_SIZE];
    strncpy(temp, html, sizeof(temp) - 1);
    temp[sizeof(temp) - 1] = '\0';
    
    // Replace <br> tags
    char* br;
    while ((br = strcasestr(temp, "<br")) != NULL) {
        char* end = strchr(br, '>');
        if (end) {
            size_t br_len = end - br + 1;
            memmove(br + 2, end + 1, strlen(end + 1) + 1);
            br[0] = '\n';
            br[1] = '\n';
        } else {
            break;
        }
    }
    
    // Replace <p> tags
    char* p;
    while ((p = strcasestr(temp, "<p")) != NULL) {
        char* end = strchr(p, '>');
        if (end) {
            memmove(p, end + 1, strlen(end + 1) + 1);
            if (p > temp && *(p - 1) != '\n') {
                memmove(p + 1, p, strlen(p) + 1);
                *p = '\n';
                p++;
            }
            if (*p != '\n') {
                memmove(p + 1, p, strlen(p) + 1);
                *p = '\n';
            }
        } else {
            break;
        }
    }
    
    // Replace </p> tags
    char* end_p;
    while ((end_p = strcasestr(temp, "</p>")) != NULL) {
        memmove(end_p, end_p + 4, strlen(end_p + 4) + 1);
        if (end_p > temp && *(end_p - 1) != '\n') {
            memmove(end_p + 1, end_p, strlen(end_p) + 1);
            *end_p = '\n';
            end_p++;
        }
        if (*end_p != '\n') {
            memmove(end_p + 1, end_p, strlen(end_p) + 1);
            *end_p = '\n';
        }
    }
    
    // Replace <h1>-<h6> tags
    for (int i = 1; i <= 6; i++) {
        char h_open[8];
        char h_close[9];
        snprintf(h_open, sizeof(h_open), "<h%d", i);
        snprintf(h_close, sizeof(h_close), "</h%d>", i);
        
        char* h;
        while ((h = strcasestr(temp, h_open)) != NULL) {
            char* end = strchr(h, '>');
            if (end) {
                memmove(h + i + 1, end + 1, strlen(end + 1) + 1);
                for (int j = 0; j < i + 1; j++) {
                    h[j] = '#';
                }
                h[i + 1] = ' ';
            } else {
                break;
            }
        }
        
        char* end_h;
        while ((end_h = strcasestr(temp, h_close)) != NULL) {
            memmove(end_h, end_h + strlen(h_close), strlen(end_h + strlen(h_close)) + 1);
            if (end_h > temp && *(end_h - 1) != '\n') {
                memmove(end_h + 1, end_h, strlen(end_h) + 1);
                *end_h = '\n';
                end_h++;
            }
            if (*end_h != '\n') {
                memmove(end_h + 1, end_h, strlen(end_h) + 1);
                *end_h = '\n';
            }
        }
    }
    
    // Replace <a> tags if preserving links
    if (preserve_links) {
        char* a;
        while ((a = strcasestr(temp, "<a ")) != NULL || (a = strcasestr(temp, "<a>")) != NULL) {
            if (!a) break;
            
            char* href_start = strcasestr(a, "href=");
            if (!href_start) break;
            
            href_start += 5;
            char quote = *href_start;
            if (quote != '"' && quote != '\'') {
                quote = '"';
            } else {
                href_start++;
            }
            
            char* href_end = strchr(href_start, quote);
            if (!href_end) break;
            
            char href[512];
            size_t href_len = href_end - href_start;
            if (href_len >= sizeof(href)) {
                href_len = sizeof(href) - 1;
            }
            memcpy(href, href_start, href_len);
            href[href_len] = '\0';
            
            char* link_text_start = strchr(href_end, '>');
            if (!link_text_start) break;
            link_text_start++;
            
            char* link_text_end = strstr(link_text_start, "</a>");
            if (!link_text_end) break;
            
            char link_text[512];
            size_t link_text_len = link_text_end - link_text_start;
            if (link_text_len >= sizeof(link_text)) {
                link_text_len = sizeof(link_text) - 1;
            }
            memcpy(link_text, link_text_start, link_text_len);
            link_text[link_text_len] = '\0';
            
            // Replace the entire link with Markdown format
            char markdown_link[1024];
            snprintf(markdown_link, sizeof(markdown_link), "[%s](%s)", link_text, href);
            
            size_t total_link_len = link_text_end + 4 - a;
            size_t markdown_link_len = strlen(markdown_link);
            
            if (markdown_link_len >= total_link_len) {
                memmove(link_text_end + 4 + (markdown_link_len - total_link_len), 
                        link_text_end + 4, 
                        strlen(link_text_end + 4) + 1);
            } else {
                memmove(link_text_end + 4 - (total_link_len - markdown_link_len), 
                        link_text_end + 4, 
                        strlen(link_text_end + 4) + 1);
            }
            
            memcpy(a, markdown_link, markdown_link_len);
            
            // Skip to after this link
            a += markdown_link_len;
        }
    } else {
        // Remove <a> tags but keep text
        char* a;
        while ((a = strcasestr(temp, "<a ")) != NULL || (a = strcasestr(temp, "<a>")) != NULL) {
            if (!a) break;
            
            char* end = strstr(a, "</a>");
            if (!end) break;
            
            char* text_start = strchr(a, '>');
            if (!text_start) break;
            text_start++;
            
            size_t text_len = end - text_start;
            memmove(a, text_start, text_len);
            memmove(a + text_len, end + 4, strlen(end + 4) + 1);
        }
    }
    
    // Remove all other HTML tags
    char* dst = markdown;
    int in_tag = 0;
    size_t written = 0;
    
    for (size_t i = 0; temp[i] && written < max_len - 1; i++) {
        if (temp[i] == '<') {
            in_tag = 1;
        } else if (temp[i] == '>' && in_tag) {
            in_tag = 0;
            // Add space after tag if needed
            if (written > 0 && dst[written - 1] != ' ' && dst[written - 1] != '\n') {
                if (written < max_len - 1) {
                    dst[written++] = ' ';
                }
            }
        } else if (!in_tag) {
            // Handle whitespace
            if (temp[i] == ' ' || temp[i] == '\t' || temp[i] == '\r') {
                if (written == 0 || dst[written - 1] != ' ') {
                    dst[written++] = ' ';
                }
            } else if (temp[i] == '\n') {
                // Handle newlines
                if (written > 0 && dst[written - 1] != '\n') {
                    dst[written++] = '\n';
                }
            } else {
                dst[written++] = temp[i];
            }
        }
    }
    
    // Ensure null termination
    if (written >= max_len) {
        written = max_len - 1;
    }
    dst[written] = '\0';
    
    // Collapse multiple newlines
    char* src = markdown;
    dst = markdown;
    int newline_count = 0;
    
    while (*src) {
        if (*src == '\n') {
            newline_count++;
            if (newline_count <= 2) {
                *dst++ = *src;
            }
        } else {
            newline_count = 0;
            *dst++ = *src;
        }
        src++;
    }
    *dst = '\0';
    
    // Trim whitespace
    size_t len = strlen(markdown);
    while (len > 0 && (markdown[len - 1] == ' ' || markdown[len - 1] == '\n' || markdown[len - 1] == '\r')) {
        markdown[--len] = '\0';
    }
}

void load_urls(char* urls[], int* count, char* url_args[], int num_args, const char* url_file) {
    *count = 0;
    
    // Add URL arguments
    for (int i = 0; i < num_args && *count < MAX_URLS; i++) {
        urls[*count] = malloc(MAX_URL_LENGTH);
        strncpy(urls[*count], url_args[i], MAX_URL_LENGTH - 1);
        urls[*count][MAX_URL_LENGTH - 1] = '\0';
        (*count)++;
    }
    
    // Add URLs from file
    if (url_file && strlen(url_file) > 0) {
        FILE* file = fopen(url_file, "r");
        if (file) {
            char line[MAX_URL_LENGTH];
            while (fgets(line, sizeof(line), file) && *count < MAX_URLS) {
                // Remove newline
                size_t len = strlen(line);
                while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r')) {
                    line[--len] = '\0';
                }
                
                // Skip empty lines and comments
                if (len == 0 || line[0] == '#') {
                    continue;
                }
                
                // Check for duplicates
                int is_duplicate = 0;
                for (int i = 0; i < *count; i++) {
                    if (strcmp(urls[i], line) == 0) {
                        is_duplicate = 1;
                        break;
                    }
                }
                
                if (!is_duplicate) {
                    urls[*count] = malloc(MAX_URL_LENGTH);
                    strncpy(urls[*count], line, MAX_URL_LENGTH - 1);
                    urls[*count][MAX_URL_LENGTH - 1] = '\0';
                    (*count)++;
                }
            }
            fclose(file);
        }
    }
}

int validate_url(const char* url) {
    if (!url || strlen(url) == 0) {
        return 0;
    }
    
    // Check for http:// or https://
    if (strncmp(url, "http://", 7) == 0 || strncmp(url, "https://", 8) == 0) {
        // Find the host part
        const char* host_start = strstr(url, "://");
        if (host_start) {
            host_start += 3;
            const char* host_end = strpbrk(host_start, "/?#");
            if (!host_end) {
                host_end = url + strlen(url);
            }
            size_t host_len = host_end - host_start;
            return host_len > 0;
        }
    }
    
    return 0;
}

void ensure_directory_exists(const char* path) {
    struct stat st = {0};
    if (stat(path, &st) == -1) {
        mkdir(path, 0755);
    }
}

void write_file(const char* path, const char* content, size_t content_len) {
    FILE* file = fopen(path, "w");
    if (file) {
        fwrite(content, 1, content_len, file);
        fclose(file);
    }
}

void write_json_results(const char* path, struct json_object* results_array, int total, int success_count, int failure_count) {
    struct json_object* obj = json_object_new_object();
    json_object_object_add(obj, "ok", json_object_new_boolean(success_count > 0));
    json_object_object_add(obj, "count", json_object_new_int(total));
    json_object_object_add(obj, "success_count", json_object_new_int(success_count));
    json_object_object_add(obj, "failure_count", json_object_new_int(failure_count));
    json_object_object_add(obj, "output_index_file", json_object_new_string(path));
    json_object_object_add(obj, "results", json_object_get(results_array));
    
    FILE* file = fopen(path, "w");
    if (file) {
        fprintf(file, "%s\n", json_object_to_json_string_ext(obj, JSON_C_TO_STRING_PRETTY));
        fclose(file);
    }
    
    json_object_put(obj);
}

void free_urls(char* urls[], int count) {
    for (int i = 0; i < count; i++) {
        free(urls[i]);
    }
}
