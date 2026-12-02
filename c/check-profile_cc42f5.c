// abstraction-provenance: {"artifact_sha256": "60f27b2fde50337165fbce35f4e0113cda35fe31b33f4729f1c550c666e27b0d", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "c"}
// check-profile.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <curl/curl.h>
#include <libxml/HTMLparser.h>
#include <libxml/xpath.h>

// Struktur für HTTP-Antwort
struct HttpResponse {
    char *data;
    size_t size;
};

// Callback-Funktion für curl
static size_t WriteCallback(void *contents, size_t size, size_t nmemb, struct HttpResponse *response) {
    size_t realsize = size * nmemb;
    char *ptr = realloc(response->data, response->size + realsize + 1);
    if (ptr == NULL) {
        fprintf(stderr, "Nicht genügend Speicher\n");
        return 0;
    }
    response->data = ptr;
    memcpy(&(response->data[response->size]), contents, realsize);
    response->size += realsize;
    response->data[response->size] = 0;
    return realsize;
}

// Gibt das aktuelle Datum im ISO-Format zurück
char* get_current_timestamp() {
    static char buffer[100];
    time_t now = time(NULL);
    strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%SZ", gmtime(&now));
    return buffer;
}

// Prüft, ob ein String einen bestimmten Substring enthält
int contains(const char *haystack, const char *needle) {
    return strstr(haystack, needle) != NULL;
}

// Prüft, ob ein String mit einem bestimmten Präfix beginnt
int starts_with(const char *str, const char *prefix) {
    return strncmp(str, prefix, strlen(prefix)) == 0;
}

// Prüft, ob ein String mit einem bestimmten Suffix endet
int ends_with(const char *str, const char *suffix) {
    size_t str_len = strlen(str);
    size_t suffix_len = strlen(suffix);
    if (suffix_len > str_len) {
        return 0;
    }
    return strcmp(str + str_len - suffix_len, suffix) == 0;
}

// Hauptfunktion
int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s <username>\n", argv[0]);
        return 1;
    }

    const char *username = argv[1];
    CURL *curl;
    CURLcode res;
    struct HttpResponse response = {0};
    int exit_code = 1;

    curl_global_init(CURL_GLOBAL_DEFAULT);
    curl = curl_easy_init();

    if (curl) {
        char url[256];
        snprintf(url, sizeof(url), "https://www.tiktok.com/@%s", username);

        // Setze User-Agent
        struct curl_slist *headers = NULL;
        headers = curl_slist_append(headers, "User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);

        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);

        res = curl_easy_perform(curl);

        if (res != CURLE_OK) {
            fprintf(stderr, "{\"error\": true, \"message\": \"%s\"}\n", curl_easy_strerror(res));
            goto cleanup;
        }

        // HTML parsen
        htmlDocPtr doc = htmlReadMemory(response.data, response.size, NULL, NULL, HTML_PARSE_RECOVER | HTML_PARSE_NOERROR);
        if (doc == NULL) {
            fprintf(stderr, "{\"error\": true, \"message\": \"Failed to parse HTML\"}\n");
            goto cleanup;
        }

        xmlXPathContextPtr xpathCtx = xmlXPathNewContext(doc);
        if (xpathCtx == NULL) {
            fprintf(stderr, "{\"error\": true, \"message\": \"Failed to create XPath context\"}\n");
            xmlFreeDoc(doc);
            goto cleanup;
        }

        // Indikatoren initialisieren
        int liveIcon = 0;
        int liveBadge = 0;
        int hasLiveBorder = 0;
        int hasLiveLink = 0;
        int liveIndicator = 0;

        // Check 1: data-e2e="live-icon"
        xmlXPathObjectPtr xpathObj = xmlXPathEvalExpression((xmlChar *)"//*[@data-e2e='live-icon']", xpathCtx);
        if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
            liveIcon = 1;
        }
        if (xpathObj) xmlXPathFreeObject(xpathObj);

        // Check 2: LIVE Badge
        xpathObj = xmlXPathEvalExpression((xmlChar *)"//*[text()='LIVE' or text()='live' or text()='Live']", xpathCtx);
        if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
            liveBadge = 1;
        }
        if (xpathObj) xmlXPathFreeObject(xpathObj);

        // Check 3: Roter Rahmen (vereinfacht)
        xpathObj = xmlXPathEvalExpression((xmlChar *)"//img[contains(@data-e2e, 'avatar')] | //div[contains(@data-e2e, 'profile-avatar')]//img | //*[@class and contains(@class, 'avatar')]//img", xpathCtx);
        if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
            // In einer echten Implementierung würden wir hier die CSS-Stile prüfen
            // Da dies in C schwierig ist, setzen wir dies vereinfacht auf 0
            hasLiveBorder = 0;
        }
        if (xpathObj) xmlXPathFreeObject(xpathObj);

        // Check 4: Live-Link
        xpathObj = xmlXPathEvalExpression((xmlChar *)"//a[contains(@href, '/live')]", xpathCtx);
        if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
            hasLiveLink = 1;
        }
        if (xpathObj) xmlXPathFreeObject(xpathObj);

        // Check 5: Live-Indikator Klasse
        xpathObj = xmlXPathEvalExpression((xmlChar *)"//*[contains(@class, 'live-indicator') or contains(@class, 'LiveBadge')]", xpathCtx);
        if (xpathObj && xpathObj->nodesetval && xpathObj->nodesetval->nodeNr > 0) {
            liveIndicator = 1;
        }
        if (xpathObj) xmlXPathFreeObject(xpathObj);

        // Gesamtstatus bestimmen
        int isLive = liveIcon || liveBadge || hasLiveBorder || hasLiveLink || liveIndicator;

        // JSON-Ausgabe
        printf("{\n");
        printf("  \"username\": \"%s\",\n", username);
        printf("  \"isLive\": %s,\n", isLive ? "true" : "false");
        printf("  \"url\": \"%s\",\n", url);
        printf("  \"timestamp\": \"%s\",\n", get_current_timestamp());
        printf("  \"indicators\": {\n");
        printf("    \"liveIcon\": %s,\n", liveIcon ? "true" : "false");
        printf("    \"liveBadge\": %s,\n", liveBadge ? "true" : "false");
        printf("    \"liveBorder\": %s,\n", hasLiveBorder ? "true" : "false");
        printf("    \"liveLink\": %s,\n", hasLiveLink ? "true" : "false");
        printf("    \"liveIndicator\": %s\n", liveIndicator ? "true" : "false");
        printf("  }\n");
        printf("}\n");

        exit_code = isLive ? 0 : 1;

        xmlXPathFreeContext(xpathCtx);
        xmlFreeDoc(doc);
    } else {
        fprintf(stderr, "{\"error\": true, \"message\": \"Failed to initialize curl\"}\n");
    }

cleanup:
    if (response.data) {
        free(response.data);
    }
    if (curl) {
        curl_easy_cleanup(curl);
    }
    curl_global_cleanup();
    return exit_code;
}
