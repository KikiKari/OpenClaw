// abstraction-provenance: {"artifact_sha256": "c36beb192e61208a07cbb7e27b03ffe9b6428adff4760ab6a375d74168f5632e", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "java"}
// tiktok-check-profile.js — portiert nach java
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

import com.microsoft.playwright.Browser;
import com.microsoft.playwright.BrowserContext;
import com.microsoft.playwright.BrowserType;
import com.microsoft.playwright.Locator;
import com.microsoft.playwright.Page;
import com.microsoft.playwright.Playwright;
import com.microsoft.playwright.options.LoadState;

import java.lang.management.ManagementFactory;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;

public class TikTokCheckProfile {
    private static final DateTimeFormatter TIMESTAMP_FORMAT =
            DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")
                    .withZone(ZoneOffset.UTC);

    public static void main(String[] args) {
        if (args.length == 0 || args[0].isEmpty()) {
            System.err.println("Usage: node tiktok-check-profile.js <username>");
            System.exit(1);
        }

        String username = args[0].replaceFirst("^@+", "");
        if (username.isEmpty()) {
            System.err.println("Username must not be empty");
            System.exit(1);
        }

        rejectBusyNode();

        try {
            boolean isLive = checkLiveStatus(username);
            System.exit(isLive ? 0 : 1);
        } catch (Throwable error) {
            System.err.println("{\n"
                    + "  \"error\": true,\n"
                    + "  \"message\": " + jsonString(error.getMessage() == null ? "" : error.getMessage()) + ",\n"
                    + "  \"timestamp\": " + jsonString(timestamp()) + "\n"
                    + "}");
            System.exit(1);
        }
    }

    private static void rejectBusyNode() {
        String rawLimit = System.getenv("TIKTOK_MAX_LOAD_PER_CPU");
        double limit;
        try {
            limit = rawLimit == null || rawLimit.trim().isEmpty()
                    ? 0.0
                    : Double.parseDouble(rawLimit.trim());
        } catch (NumberFormatException ignored) {
            return;
        }

        if (!Double.isFinite(limit) || limit <= 0) {
            return;
        }

        int cpuCount = Math.max(1, Runtime.getRuntime().availableProcessors());
        double loadAverage = ManagementFactory.getOperatingSystemMXBean().getSystemLoadAverage();
        double normalizedLoad = loadAverage / cpuCount;

        if (normalizedLoad > limit) {
            System.err.printf(Locale.US, "NODE_BUSY normalizedLoad=%.2f limit=%.2f%n",
                    normalizedLoad, limit);
            System.exit(75);
        }
    }

    private static boolean checkLiveStatus(String username) {
        try (Playwright playwright = Playwright.create()) {
            BrowserType.LaunchOptions launchOptions =
                    new BrowserType.LaunchOptions().setHeadless(true);
            Path snapChromium = Paths.get("/snap/bin/chromium");
            if (Files.exists(snapChromium)) {
                launchOptions.setExecutablePath(snapChromium);
            }

            Browser browser = playwright.chromium().launch(launchOptions);
            BrowserContext context = browser.newContext(
                    new Browser.NewContextOptions()
                            .setUserAgent("Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
                                    + "AppleWebKit/537.36 (KHTML, like Gecko) "
                                    + "Chrome/120.0.0.0 Safari/537.36")
                            .setViewportSize(1920, 1080));
            Page page = context.newPage();

            try {
                // Zum Profil navigieren
                page.navigate("https://www.tiktok.com/@" + username,
                        new Page.NavigateOptions()
                                .setWaitUntil(LoadState.DOMCONTENTLOADED)
                                .setTimeout(30000));

                // Auf den initialen Seitenaufbau warten
                page.waitForTimeout(2000);

                // DSGVO-Banner schließen – mehrere Varianten ausprobieren
                // Variante 1: „Verstanden“-Button (deutsch)
                Locator verstandenButton = page.locator(
                        "button:has-text(\"Verstanden\"), "
                                + "[data-e2e=\"cookie-banner-accept\"], "
                                + "button:has-text(\"Accept\")");
                if (exists(verstandenButton)) {
                    try {
                        verstandenButton.first().click();
                    } catch (Throwable ignored) {
                    }
                    page.waitForTimeout(1000);
                }

                // Variante 2: Andere Cookie-Buttons
                String[] cookieSelectors = {
                        "button:has-text(\"Akzeptieren\")",
                        "button:has-text(\"Alle akzeptieren\")",
                        "button:has-text(\"Allow all\")",
                        "button:has-text(\"Accept all\")",
                        "button.TUXButton:has-text(\"Accept\")",
                        "[data-testid=\"cookie-policy-banner-accept\"]"
                };

                for (String selector : cookieSelectors) {
                    Locator button = page.locator(selector);
                    if (exists(button)) {
                        try {
                            button.first().click();
                        } catch (Throwable ignored) {
                        }
                        page.waitForTimeout(500);
                        break;
                    }
                }

                // Auf das vollständige Laden („Erneute Veröffentlichungen“-Reiter) warten
                // Dieser Reiter erscheint erst, wenn die Seite vollständig geladen ist
                page.waitForTimeout(3000);

                // Zusätzlich auf network idle für API-Aufrufe warten
                try {
                    page.waitForLoadState(LoadState.NETWORKIDLE,
                            new Page.WaitForLoadStateOptions().setTimeout(5000));
                } catch (Throwable ignored) {
                    // Ignorieren – die Seite sollte trotzdem ausreichend geladen sein
                }

                // Noch einmal für die Live-Status-Prüfung durch TikTok warten
                page.waitForTimeout(2000);

                // Screenshot zur Fehlersuche (optional, nur bei DEBUG=1)
                if ("1".equals(System.getenv("DEBUG"))) {
                    page.screenshot(new Page.ScreenshotOptions()
                            .setPath(Paths.get("/tmp/tiktok-" + username + ".png")));
                }

                // LIVE-Indikatoren prüfen
                // Methode 1: data-e2e="live-icon"
                Locator profileScope = page.locator(
                        "[data-e2e=\"creator-page-header\"], [data-e2e=\"profile-avatar\"]");
                Locator liveIcon = profileScope.locator("[data-e2e=\"live-icon\"]").first();
                boolean liveIconVisible = isVisible(liveIcon);

                // Methode 2: LIVE-Text/Badge (auf Profilkopf oder Avatar begrenzt)
                Locator profileBadge = profileScope
                        .getByText(Pattern.compile("^LIVE$", Pattern.CASE_INSENSITIVE))
                        .first();
                boolean liveBadgeVisible = isVisible(profileBadge);

                // Methode 3: Roter Rahmen um das Profilbild – mehrere Selektoren
                String[] profileSelectors = {
                        "img[data-e2e=\"avatar\"]",
                        "div[data-e2e=\"profile-avatar\"] img",
                        "[data-e2e=\"creator-page-header\"] img[alt*=\"profile\"]"
                };

                boolean hasLiveBorder = false;
                for (String selector : profileSelectors) {
                    Locator profileImage = page.locator(selector).first();
                    if (exists(profileImage)) {
                        Object result = profileImage.evaluate(
                                "(el) => {"
                                        + "const computed = window.getComputedStyle(el);"
                                        + "const parent = el.parentElement;"
                                        + "const parentComputed = parent ? window.getComputedStyle(parent) : null;"
                                        + "return {"
                                        + "borderColor: computed.borderColor,"
                                        + "borderStyle: computed.borderStyle,"
                                        + "borderWidth: computed.borderWidth,"
                                        + "outlineColor: computed.outlineColor,"
                                        + "boxShadow: computed.boxShadow,"
                                        + "parentBorderColor: parentComputed ? parentComputed.borderColor : null,"
                                        + "parentBorderStyle: parentComputed ? parentComputed.borderStyle : null,"
                                        + "parentBorderWidth: parentComputed ? parentComputed.borderWidth : null"
                                        + "};"
                                        + "}");

                        Map<?, ?> styles = (Map<?, ?>) result;

                        // Auf rote/farbige Live-Rahmen prüfen
                        Object[] redIndicators = {
                                styles.get("borderColor"),
                                styles.get("outlineColor"),
                                styles.get("parentBorderColor")
                        };

                        for (Object colorValue : redIndicators) {
                            if (colorValue != null) {
                                String color = colorValue.toString();
                                if (color.contains("255")
                                        || color.contains("red")
                                        || color.contains("rgb(254")
                                        || color.contains("fe2c55")
                                        || color.contains("#fe2c")) {
                                    hasLiveBorder = true;
                                    break;
                                }
                            }
                        }

                        // Box-Shadow als Live-Indikator (TikTok nutzt oft Glow-Effekte)
                        Object boxShadowValue = styles.get("boxShadow");
                        if (boxShadowValue != null) {
                            String boxShadow = boxShadowValue.toString();
                            if (boxShadow.contains("255") || boxShadow.contains("254")) {
                                hasLiveBorder = true;
                            }
                        }

                        if (hasLiveBorder) {
                            break;
                        }
                    }
                }

                // Methode 4: Live-Link oder Live-Button prüfen
                Locator liveLink = page.locator("a[href*=\"/@" + username + "/live\"]");
                boolean hasLiveLink = exists(liveLink);

                // Methode 5: Pulsierenden roten Punkt (Live-Indikator) prüfen
                Locator liveIndicator = profileScope.locator(
                        "[class*=\"live-indicator\"], div[class*=\"LiveBadge\"]").first();
                boolean liveIndicatorVisible = isVisible(liveIndicator);

                boolean isLive = liveIconVisible
                        || liveBadgeVisible
                        || hasLiveBorder
                        || hasLiveLink
                        || liveIndicatorVisible;

                System.out.println("{\n"
                        + "  \"username\": " + jsonString(username) + ",\n"
                        + "  \"isLive\": " + isLive + ",\n"
                        + "  \"timestamp\": " + jsonString(timestamp()) + ",\n"
                        + "  \"indicators\": {\n"
                        + "    \"liveIcon\": " + liveIconVisible + ",\n"
                        + "    \"liveBadge\": " + liveBadgeVisible + ",\n"
                        + "    \"liveBorder\": " + hasLiveBorder + ",\n"
                        + "    \"liveLink\": " + hasLiveLink + ",\n"
                        + "    \"liveIndicator\": " + liveIndicatorVisible + "\n"
                        + "  }\n"
                        + "}");

                browser.close();
                return isLive;
            } catch (Throwable error) {
                try {
                    browser.close();
                } catch (Throwable ignored) {
                }

                StringWriterWithStack stack = new StringWriterWithStack(error);
                System.err.println("{\n"
                        + "  \"error\": true,\n"
                        + "  \"message\": " + jsonString(error.getMessage() == null ? "" : error.getMessage()) + ",\n"
                        + "  \"stack\": " + jsonString(stack.toString()) + ",\n"
                        + "  \"timestamp\": " + jsonString(timestamp()) + "\n"
                        + "}");
                System.exit(1);
                return false;
            }
        }
    }

    private static boolean exists(Locator locator) {
        try {
            return locator.count() > 0;
        } catch (Throwable ignored) {
            return false;
        }
    }

    private static boolean isVisible(Locator locator) {
        try {
            return locator.isVisible();
        } catch (Throwable ignored) {
            return false;
        }
    }

    private static String timestamp() {
        return TIMESTAMP_FORMAT.format(Instant.now());
    }

    private static String jsonString(String value) {
        StringBuilder result = new StringBuilder("\"");
        for (int i = 0; i < value.length(); i++) {
            char c = value.charAt(i);
            switch (c) {
                case '"':
                    result.append("\\\"");
                    break;
                case '\\':
                    result.append("\\\\");
                    break;
                case '\b':
                    result.append("\\b");
                    break;
                case '\f':
                    result.append("\\f");
                    break;
                case '\n':
                    result.append("\\n");
                    break;
                case '\r':
                    result.append("\\r");
                    break;
                case '\t':
                    result.append("\\t");
                    break;
                default:
                    if (c < 0x20) {
                        result.append(String.format(Locale.ROOT, "\\u%04x", (int) c));
                    } else {
                        result.append(c);
                    }
            }
        }
        return result.append('"').toString();
    }

    private static final class StringWriterWithStack {
        private final String stack;

        private StringWriterWithStack(Throwable error) {
            java.io.StringWriter writer = new java.io.StringWriter();
            error.printStackTrace(new java.io.PrintWriter(writer));
            this.stack = writer.toString();
        }

        @Override
        public String toString() {
            return stack;
        }
    }
}
