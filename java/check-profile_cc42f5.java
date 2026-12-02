// abstraction-provenance: {"artifact_sha256": "605be09affd833e7c82c7cd98c3a6fc2e877ccd15f401feda9d84ba77bb4964f", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "java"}
// check-profile.js — portiert nach java
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.Arrays;
import java.util.List;
import java.util.concurrent.TimeUnit;
import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import org.openqa.selenium.By;
import org.openqa.selenium.JavascriptExecutor;
import org.openqa.selenium.WebDriver;
import org.openqa.selenium.WebElement;
import org.openqa.selenium.chrome.ChromeDriver;
import org.openqa.selenium.chrome.ChromeOptions;
import org.openqa.selenium.support.ui.WebDriverWait;
import org.openqa.selenium.support.ui.ExpectedConditions;

public class CheckProfile {

    // LEGACY PROTOTYPE: broad visual selectors may produce false positives.
    // Use tiktok-monitor/tiktok_dispatch.py for account-scoped classification.

    public static void main(String[] args) {
        if (args.length < 1) {
            System.err.println("Usage: java CheckProfile <username>");
            System.exit(1);
        }

        String username = args[0];
        WebDriver driver = null;

        try {
            // Setup Chrome options
            ChromeOptions options = new ChromeOptions();
            options.addArguments("--headless=new");
            options.addArguments("--no-sandbox");
            options.addArguments("--disable-dev-shm-usage");
            options.addArguments("--user-agent=Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
            options.addArguments("--window-size=1920,1080");

            // Initialize the ChromeDriver
            driver = new ChromeDriver(options);

            // Navigate to TikTok profile
            driver.get("https://www.tiktok.com/@" + username);
            Thread.sleep(2000);

            // Close GDPR banner
            List<String> consentSelectors = Arrays.asList(
                "button:contains('Verstanden')",
                "[data-e2e='cookie-banner-accept']",
                "button:contains('Accept')",
                "button:contains('Akzeptieren')",
                "button:contains('Alle akzeptieren')",
                "button:contains('Allow all')",
                "button:contains('Accept all')"
            );

            for (String selector : consentSelectors) {
                try {
                    WebElement btn = driver.findElement(By.cssSelector(selector));
                    if (btn != null) {
                        btn.click();
                        Thread.sleep(1000);
                        break;
                    }
                } catch (Exception e) {
                    // Continue to next selector
                }
            }

            // Wait for full loading
            Thread.sleep(3000);
            try {
                WebDriverWait wait = new WebDriverWait(driver, 5);
                wait.until(ExpectedConditions.jsReturnsValue("return document.readyState === 'complete'"));
            } catch (Exception e) {
                // Ignore timeout
            }
            Thread.sleep(2000);

            // Check 1: data-e2e="live-icon"
            WebElement liveIcon = null;
            try {
                liveIcon = driver.findElement(By.cssSelector("[data-e2e='live-icon']"));
            } catch (Exception e) {
                // Element not found
            }

            // Check 2: LIVE Badge (exact text match, not substring)
            boolean liveBadgeVisible = false;
            try {
                WebElement liveBadge = driver.findElement(By.xpath("//text()[normalize-space()='LIVE']/.."));
                liveBadgeVisible = liveBadge.isDisplayed();
            } catch (Exception e) {
                // Element not found or not visible
            }

            // Check 3: Red border around profile picture
            boolean hasLiveBorder = false;
            List<String> profileSelectors = Arrays.asList(
                "img[data-e2e='avatar']",
                "div[data-e2e='profile-avatar'] img",
                "[class*='avatar'] img"
            );

            JavascriptExecutor js = (JavascriptExecutor) driver;
            for (String selector : profileSelectors) {
                try {
                    WebElement profileImg = driver.findElement(By.cssSelector(selector));
                    if (profileImg != null) {
                        String script = "var el = arguments[0];" +
                                "var computed = window.getComputedStyle(el);" +
                                "var parent = el.parentElement;" +
                                "var parentComputed = parent ? window.getComputedStyle(parent) : null;" +
                                "return {" +
                                "  borderColor: computed.borderColor," +
                                "  outlineColor: computed.outlineColor," +
                                "  boxShadow: computed.boxShadow," +
                                "  parentBorderColor: parentComputed ? parentComputed.borderColor : null" +
                                "};";
                        
                        @SuppressWarnings("unchecked")
                        java.util.Map<String, String> styles = (java.util.Map<String, String>) js.executeScript(script, profileImg);
                        
                        String[] redIndicators = {
                            styles.get("borderColor"),
                            styles.get("outlineColor"),
                            styles.get("parentBorderColor")
                        };
                        
                        for (String color : redIndicators) {
                            if (color != null && (color.contains("255") || color.contains("fe2c55") || color.contains("#fe2c"))) {
                                hasLiveBorder = true;
                                break;
                            }
                        }
                        
                        String boxShadow = styles.get("boxShadow");
                        if (boxShadow != null && (boxShadow.contains("255") || boxShadow.contains("254"))) {
                            hasLiveBorder = true;
                        }
                        
                        if (hasLiveBorder) break;
                    }
                } catch (Exception e) {
                    // Continue to next selector
                }
            }

            // Check 4: Live link
            WebElement liveLink = null;
            try {
                liveLink = driver.findElement(By.cssSelector("a[href*='/live']"));
            } catch (Exception e) {
                // Element not found
            }
            boolean hasLiveLink = liveLink != null;

            // Check 5: Live indicator class
            WebElement liveIndicator = null;
            try {
                liveIndicator = driver.findElement(By.cssSelector("[class*='live-indicator'], div[class*='LiveBadge']"));
            } catch (Exception e) {
                // Element not found
            }

            boolean isLive = liveIcon != null || liveBadgeVisible || hasLiveBorder || hasLiveLink || liveIndicator != null;
            String url = driver.getCurrentUrl();

            // Create result object
            Result result = new Result();
            result.username = username;
            result.isLive = isLive;
            result.url = url;
            result.timestamp = LocalDateTime.now().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
            
            Indicators indicators = new Indicators();
            indicators.liveIcon = liveIcon != null;
            indicators.liveBadge = liveBadgeVisible;
            indicators.liveBorder = hasLiveBorder;
            indicators.liveLink = hasLiveLink;
            indicators.liveIndicator = liveIndicator != null;
            result.indicators = indicators;

            Gson gson = new GsonBuilder().setPrettyPrinting().create();
            System.out.println(gson.toJson(result));

            System.exit(isLive ? 0 : 1);

        } catch (Exception error) {
            ErrorResult errorResult = new ErrorResult();
            errorResult.error = true;
            errorResult.message = error.getMessage();
            
            Gson gson = new Gson();
            System.err.println(gson.toJson(errorResult));
            System.exit(1);
        } finally {
            if (driver != null) {
                driver.quit();
            }
        }
    }

    // Helper classes for JSON output
    static class Result {
        String username;
        boolean isLive;
        String url;
        String timestamp;
        Indicators indicators;
    }

    static class Indicators {
        boolean liveIcon;
        boolean liveBadge;
        boolean liveBorder;
        boolean liveLink;
        boolean liveIndicator;
    }

    static class ErrorResult {
        boolean error;
        String message;
    }
}
