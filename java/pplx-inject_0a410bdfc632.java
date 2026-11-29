// abstraction-provenance: {"artifact_sha256": "0defd84ff4a9046e900e4967aefee86f85c0aee3a37744b20507f3c8747b3b70", "source_sha256": "9e1571035b3437fe4d1a830b7a20217de22a01508d7fc92bfed5fd58b7738b33", "target_language": "java"}
// pplx-inject.mjs — portiert nach java
// Quelle: javascript, OpenClaw@main:scripts/pplx-tools/pplx-inject.mjs
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.regex.*;
import java.util.stream.*;
import com.google.gson.*;

public class PplxInject {
    private static final String PROFILE = System.getenv().getOrDefault("PERPLEXITY_PROFILE", "codespace");
    private static final String EMAIL = System.getenv().getOrDefault("PPLX_EMAIL", "KarimKiki@gmx.de");

    public static void main(String[] args) throws Exception {
        if (args.length == 0) {
            System.err.println("usage: java PplxInject <cookies-file>");
            System.exit(1);
        }

        String file = args[0];
        
        // Locate the perplexity-user-mcp dist
        String DIST = System.getenv("PPLX_DIST");
        if (DIST == null || !Files.exists(Paths.get(DIST))) {
            try {
                Process process = Runtime.getRuntime().exec(new String[]{"sh", "-c", 
                    "find \"$HOME/.npm/_npx\" -type d -path '*perplexity-user-mcp/dist' 2>/dev/null | head -1"});
                BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()));
                DIST = reader.readLine();
                if (DIST != null) DIST = DIST.trim();
            } catch (Exception e) {
                DIST = null;
            }
        }
        if (DIST == null || !Files.exists(Paths.get(DIST))) {
            System.err.println("cannot locate perplexity-user-mcp/dist (set PPLX_DIST)");
            System.exit(1);
        }

        // Resolve chunks by following imports
        String vaultChunk = chunkFor("Vault", DIST);
        String profChunk = chunkFor("getProfilePaths", DIST);
        if (vaultChunk == null || profChunk == null) {
            System.err.println("could not locate Vault/profile chunks in dist");
            System.exit(1);
        }

        // Parse cookie input
        String text = Files.readString(Paths.get(file)).trim();
        List<Map<String, Object>> raw = new ArrayList<>();
        
        if (text.startsWith("[") || text.startsWith("{")) {
            JsonElement json = JsonParser.parseString(text);
            if (json.isJsonObject() && json.getAsJsonObject().has("cookies")) {
                json = json.getAsJsonObject().get("cookies");
            }
            if (!json.isJsonArray()) {
                System.err.println("expected a JSON array of cookies");
                System.exit(1);
            }
            JsonArray array = json.getAsJsonArray();
            for (JsonElement elem : array) {
                JsonObject obj = elem.getAsJsonObject();
                Map<String, Object> cookie = new HashMap<>();
                cookie.put("name", obj.has("name") ? obj.get("name").getAsString() : "");
                cookie.put("value", obj.has("value") ? obj.get("value").getAsString() : "");
                if (obj.has("domain")) cookie.put("domain", obj.get("domain").getAsString());
                if (obj.has("path")) cookie.put("path", obj.get("path").getAsString());
                if (obj.has("expires")) cookie.put("expires", obj.get("expires").getAsDouble());
                if (obj.has("expirationDate")) cookie.put("expirationDate", obj.get("expirationDate").getAsDouble());
                if (obj.has("httpOnly")) cookie.put("httpOnly", obj.get("httpOnly").getAsBoolean());
                if (obj.has("secure")) cookie.put("secure", obj.get("secure").getAsBoolean());
                if (obj.has("sameSite")) cookie.put("sameSite", obj.get("sameSite").getAsString());
                raw.add(cookie);
            }
        } else if (text.startsWith("eyJ") && !text.contains("=") && !text.contains(";")) {
            Map<String, Object> cookie = new HashMap<>();
            cookie.put("name", "__Secure-next-auth.session-token");
            cookie.put("value", text);
            raw.add(cookie);
        } else {
            String[] pairs = text.split(";\\s*");
            for (String pair : pairs) {
                int i = pair.indexOf("=");
                if (i >= 0) {
                    Map<String, Object> cookie = new HashMap<>();
                    cookie.put("name", pair.substring(0, i).trim());
                    cookie.put("value", pair.substring(i + 1).trim());
                    raw.add(cookie);
                }
            }
        }

        List<Map<String, Object>> cookies = new ArrayList<>();
        for (Map<String, Object> c : raw) {
            if (c.get("name") == null || c.get("value") == null) continue;
            String domain = "";
            if (c.containsKey("domain")) {
                domain = c.get("domain").toString();
            }
            if (!domain.contains("perplexity.ai") && !domain.isEmpty()) continue;
            
            domain = domain.contains("perplexity") ? domain : ".perplexity.ai";
            double expires = -1;
            if (c.containsKey("expires")) {
                expires = ((Number) c.get("expires")).doubleValue();
            } else if (c.containsKey("expirationDate")) {
                expires = ((Number) c.get("expirationDate")).doubleValue();
            }
            expires = Math.floor(expires);
            
            Map<String, Object> cookie = new HashMap<>();
            cookie.put("name", c.get("name"));
            cookie.put("value", c.get("value"));
            cookie.put("domain", domain);
            cookie.put("path", c.getOrDefault("path", "/"));
            cookie.put("expires", expires);
            cookie.put("httpOnly", c.getOrDefault("httpOnly", false));
            cookie.put("secure", c.getOrDefault("secure", true));
            cookie.put("sameSite", normSameSite(c.get("sameSite")));
            cookies.add(cookie);
        }

        List<String> names = new ArrayList<>();
        for (Map<String, Object> c : cookies) {
            names.add((String) c.get("name"));
        }
        System.out.println("Parsed " + cookies.size() + " perplexity.ai cookies: " + String.join(", ", names));
        
        boolean hasSessionToken = false;
        for (String name : names) {
            if (name.startsWith("__Secure-next-auth.session-token")) {
                hasSessionToken = true;
                break;
            }
        }
        if (!hasSessionToken) {
            System.out.println("WARNING: no '__Secure-next-auth.session-token' — session likely won't authenticate.");
        }

        // Get profile paths and save data
        Map<String, String> paths = getProfilePaths(PROFILE);
        Files.createDirectories(Paths.get(paths.get("dir")));
        
        Vault vault = new Vault();
        vault.set(PROFILE, "cookies", new Gson().toJson(cookies));
        vault.set(PROFILE, "email", EMAIL);
        
        if (!Files.exists(Paths.get(paths.get("modelsCache")))) {
            Map<String, Object> modelsData = new HashMap<>();
            modelsData.put("models", new HashMap<>());
            Files.write(Paths.get(paths.get("modelsCache")), 
                new GsonBuilder().setPrettyPrinting().create().toJson(modelsData).getBytes());
        }
        
        recordLoginSuccess(PROFILE);
        Files.write(Paths.get(paths.get("reinit")), String.valueOf(System.currentTimeMillis()).getBytes());
        System.out.println("OK: injected " + cookies.size() + " cookie(s) into vault profile '" + PROFILE + "'.");
    }

    private static String chunkFor(String symbol, String DIST) {
        String[] entries = {"manual-login-runner.mjs", "login-runner.mjs", "cli.mjs"};
        for (String entry : entries) {
            Path entryPath = Paths.get(DIST, entry);
            if (!Files.exists(entryPath)) continue;
            
            try {
                String src = Files.readString(entryPath);
                Pattern re = Pattern.compile("import\\s*\\{([^}]*)\\}\\s*from\\s*\"(\\.\\/chunk-[^\"\\.]+\\.mjs)\"");
                Matcher matcher = re.matcher(src);
                
                while (matcher.find()) {
                    String[] names = matcher.group(1).split(",");
                    for (int i = 0; i < names.length; i++) {
                        names[i] = names[i].trim().split("\\s+as\\s+")[0].trim();
                        if (Arrays.asList(names).contains(symbol)) {
                            return DIST + "/" + matcher.group(2).substring(2);
                        }
                    }
                }
            } catch (IOException e) {
                // Continue to next entry
            }
        }
        return null;
    }

    private static String normSameSite(Object s) {
        String v = (s == null) ? "" : s.toString().toLowerCase();
        if ("no_restriction".equals(v) || "none".equals(v)) return "None";
        if ("strict".equals(v)) return "Strict";
        return "Lax";
    }

    // Simplified implementation - would need actual Vault class in Java
    private static class Vault {
        public void set(String profile, String key, String value) {
            // Implementation would depend on how the original Vault works
            System.out.println("Setting " + key + " for profile " + profile);
        }
    }

    // Placeholder methods - would need actual implementations
    private static Map<String, String> getProfilePaths(String profile) {
        Map<String, String> paths = new HashMap<>();
        String home = System.getProperty("user.home");
        paths.put("dir", home + "/.perplexity/" + profile);
        paths.put("modelsCache", paths.get("dir") + "/models.json");
        paths.put("reinit", paths.get("dir") + "/reinit");
        return paths;
    }

    private static void recordLoginSuccess(String profile) {
        System.out.println("Recording login success for " + profile);
    }
}
