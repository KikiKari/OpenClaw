// abstraction-provenance: {"artifact_sha256": "944247507336948696051bf139073a86401ef7462407eea6b0a4475a1fd02e88", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "java"}
// check-profile.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.net.*;
import java.nio.file.*;
import java.time.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.regex.*;
import org.openqa.selenium.*;
import org.openqa.selenium.chrome.*;
import org.openqa.selenium.support.ui.*;
import com.google.gson.*;

public class CheckProfile {
    
    private static final String USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36";
    
    public static void main(String[] args) {
        if (args.length == 0) {
            System.err.println("Usage: java CheckProfile <username>");
            System.exit(1);
        }
        
        String username = args[0];
        WebDriver driver = null;
        
        try {
            ChromeOptions options = new ChromeOptions();
            options.addArguments("--headless=new");
            options.addArguments("--no-sandbox");
            options.addArguments("--disable-dev-shm-usage");
            options.addArguments("--user-agent=" + USER_AGENT);
            options.addArguments("--window-size=1920,1080");
            
            driver = new ChromeDriver(options);
            driver.manage().timeouts().pageLoadTimeout(Duration.ofSeconds(30));
            
            driver.get("https://www.tiktok.com/@" + username);
            
            WebDriverWait wait = new WebDriverWait(driver, Duration.ofSeconds(10));
            
            // DSGVO-Banner schließen
            String[] consentSelectors = {
                "button:contains('Verstanden')",
                "[data-e2e='cookie-banner-accept']",
                "button:contains('Accept')",
                "button:contains('Akzeptieren')",
                "button:contains('Alle akzeptieren')",
                "button:contains('Allow all')",
                "button:contains('Accept all')"
            };
            
            for (String selector : consentSelectors) {
                try {
                    WebElement btn = driver.findElement(By.cssSelector(selector));
                    if (btn.isDisplayed()) {
                        btn.click();
                        Thread.sleep(1000);
                        break;
                    }
                } catch (Exception e) {
                    // Element nicht gefunden, weiter mit nächstem Selector
                }
            }
            
            // Warte auf vollständiges Laden
            Thread.sleep(3000);
            try {
                wait.until(driver -> ((JavascriptExecutor) driver).executeScript("return document.readyState").equals("complete"));
            } catch (Exception e) {
                // Timeout ignorieren
            }
            Thread.sleep(2000);
            
            // Check 1: data-e2e="live-icon"
            boolean hasLiveIcon = false;
            try {
                driver.findElement(By.cssSelector("[data-e2e='live-icon']"));
                hasLiveIcon = true;
            } catch (Exception e) {
                // Element nicht gefunden
            }
            
            // Check 2: LIVE Badge (exakter Text-Match, nicht substring)
            boolean hasLiveBadge = false;
            try {
                List<WebElement> elements = driver.findElements(By.xpath("//*[text()]"));
                for (WebElement element : elements) {
                    String text = element.getText().trim();
                    if (text.matches("(?i)^LIVE$")) {
                        hasLiveBadge = element.isDisplayed();
                        break;
                    }
                }
            } catch (Exception e) {
                // Fehler beim Suchen
            }
            
            // Check 3: Roter Rahmen um Profilbild
            boolean hasLiveBorder = false;
            String[] profileSelectors = {
                "img[data-e2e='avatar']",
                "div[data-e2e='profile-avatar'] img",
                "[class*='avatar'] img"
            };
            
            for (String selector : profileSelectors) {
                try {
                    WebElement profileImg = driver.findElement(By.cssSelector(selector));
                    if (profileImg != null) {
                        JavascriptExecutor js = (JavascriptExecutor) driver;
                        Map<String, Object> styles = (Map<String, Object>) js.executeScript(
                            "var el = arguments[0];" +
                            "var computed = window.getComputedStyle(el);" +
                            "var parent = el.parentElement;" +
                            "var parentComputed = parent ? window.getComputedStyle(parent) : null;" +
                            "return {" +
                            "  'borderColor': computed.borderColor," +
                            "  'outlineColor': computed.outlineColor," +
                            "  'boxShadow': computed.boxShadow," +
                            "  'parentBorderColor': parentComputed ? parentComputed.borderColor : null" +
                            "};", profileImg);
                        
                        String[] redIndicators = {
                            (String) styles.get("borderColor"),
                            (String) styles.get("outlineColor"),
                            (String) styles.get("parentBorderColor")
                        };
                        
                        for (String color : redIndicators) {
                            if (color != null && (color.contains("255") || color.contains("fe2c55") || color.contains("#fe2c"))) {
                                hasLiveBorder = true;
                                break;
                            }
                        }
                        
                        String boxShadow = (String) styles.get("boxShadow");
                        if (boxShadow != null && (boxShadow.contains("255") || boxShadow.contains("254"))) {
                            hasLiveBorder = true;
                        }
                        
                        if (hasLiveBorder) break;
                    }
                } catch (Exception e) {
                    // Element nicht gefunden oder Fehler bei Styles
                }
            }
            
            // Check 4: Live-Link
            boolean hasLiveLink = false;
            try {
                List<WebElement> links = driver.findElements(By.tagName("a"));
                for (WebElement link : links) {
                    String href = link.getAttribute("href");
                    if (href != null && href.contains("/live")) {
                        hasLiveLink = true;
                        break;
                    }
                }
            } catch (Exception e) {
                // Fehler beim Suchen
            }
            
            // Check 5: Live-Indikator Klasse
            boolean hasLiveIndicator = false;
            try {
                List<WebElement> elements = driver.findElements(By.cssSelector("*"));
                for (WebElement element : elements) {
                    String className = element.getAttribute("class");
                    if (className != null && (className.contains("live-indicator") || className.contains("LiveBadge"))) {
                        hasLiveIndicator = true;
                        break;
                    }
                }
            } catch (Exception e) {
                // Fehler beim Suchen
            }
            
            boolean isLive = hasLiveIcon || hasLiveBadge || hasLiveBorder || hasLiveLink || hasLiveIndicator;
            String url = driver.getCurrentUrl();
            
            JsonObject result = new JsonObject();
            result.addProperty("username", username);
            result.addProperty("isLive", isLive);
            result.addProperty("url", url);
            result.addProperty("timestamp", Instant.now().toString());
            
            JsonObject indicators = new JsonObject();
            indicators.addProperty("liveIcon", hasLiveIcon);
            indicators.addProperty("liveBadge", hasLiveBadge);
            indicators.addProperty("liveBorder", hasLiveBorder);
            indicators.addProperty("liveLink", hasLiveLink);
            indicators.addProperty("liveIndicator", hasLiveIndicator);
            result.add("indicators", indicators);
            
            Gson gson = new GsonBuilder().setPrettyPrinting().create();
            System.out.println(gson.toJson(result));
            
            System.exit(isLive ? 0 : 1);
            
        } catch (Exception error) {
            JsonObject errorResult = new JsonObject();
            errorResult.addProperty("error", true);
            errorResult.addProperty("message", error.getMessage());
            
            Gson gson = new GsonBuilder().setPrettyPrinting().create();
            System.err.println(gson.toJson(errorResult));
            System.exit(1);
        } finally {
            if (driver != null) {
                try {
                    driver.quit();
                } catch (Exception e) {
                    // Ignoriere Fehler beim Schließen
                }
            }
        }
    }
}
