// abstraction-provenance: {"artifact_sha256": "d77aed9e6af49832e04f8aeda905747f60989ca80e449dcf7b1f753a748097f7", "source_sha256": "f6c7bd2581ab63fdb19f7caaff8e9c362e279303a47e4efe1873b2e652a7fbc8", "target_language": "java"}
// generate-host-env-security-policy-swift.mjs — portiert nach java
// Quelle: javascript, Manager: generate-host-env-security-policy-swift.mjs
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;
import com.google.gson.Gson;
import com.google.gson.reflect.TypeToken;
import java.lang.reflect.Type;

public class GenerateHostEnvSecurityPolicySwift {

    // Struktur zur Abbildung der JSON-Daten
    static class HostEnvSecurityPolicy {
        Set<String> blockedInheritedKeys;
        Set<String> blockedInheritedPrefixes;
        Set<String> blockedKeys;
        Set<String> blockedOverrideKeys;
        Set<String> blockedOverridePrefixes;
        Set<String> blockedPrefixes;
    }

    public static void main(String[] args) {
        boolean checkOnly = false;
        boolean writeMode = false;

        for (String arg : args) {
            if ("--check".equals(arg)) {
                checkOnly = true;
            } else if ("--write".equals(arg)) {
                writeMode = true;
            }
        }

        if (checkOnly && writeMode) {
            System.err.println("Use either --check or --write, not both.");
            System.exit(1);
        }

        // Pfadberechnung (entspricht der Logik in Node.js)
        // In einer Java-Umgebung ohne direkten Zugriff auf das Modul-Meta-URL ist dies eine Annahme
        // basierend auf der Struktur des Projekts.
        Path currentDir = Paths.get(".").toAbsolutePath().normalize();
        Path repoRoot = currentDir.getParent().getParent(); // Annahme: Skript liegt in scripts/
        
        // Korrigierte Pfadannahme basierend auf der Struktur:
        // Wenn das Skript in 'scripts/' liegt, ist repoRoot das Elternverzeichnis von 'scripts'.
        // Da wir das Skript selbst nicht kennen, nehmen wir an, dass wir von einem Punkt aus starten,
        // der das Wurzelverzeichnis des Repositories repräsentiert, oder wir müssen die Pfade hartcodieren.
        // Wir verwenden die Pfadstruktur aus dem Skript:
        // here = path.dirname(fileURLToPath(import.meta.url));
        // repoRoot = path.resolve(here, "..");
        
        // Da wir keine direkte Entsprechung für 'import.meta.url' haben, nehmen wir an,
        // dass der Aufruf von einem Ort aus erfolgt, der die korrekte Basis für die Pfade liefert.
        // Wir setzen repoRoot auf das Verzeichnis, das die Struktur 'apps/macos/Sources/OpenClaw' enthält.
        
        // Für eine robuste Lösung müsste man die Laufzeitumgebung kennen. Wir simulieren die Pfadberechnung:
        Path policyPath = repoRoot.resolve("src").resolve("infra").resolve("host-env-security-policy.json");
        Path outputPath = repoRoot.resolve("apps").resolve("macos").resolve("Sources").resolve("OpenClaw").resolve("HostEnvSecurityPolicy.generated.swift");

        // Lese die Rohdaten
        String rawPolicyJson;
        try {
            rawPolicyJson = new String(Files.readAllBytes(policyPath));
        } catch (IOException e) {
            System.err.println("Error reading policy file: " + policyPath);
            e.printStackTrace();
            System.exit(1);
            return;
        }

        // Parsen der JSON
        Gson gson = new Gson();
        Type policyType = new TypeToken<HostEnvSecurityPolicy>(){}.getType();
        HostEnvSecurityPolicy policy;
        try {
            policy = gson.fromJson(rawPolicyJson, policyType);
        } catch (Exception e) {
            System.err.println("Error parsing JSON policy: " + e.getMessage());
            e.printStackTrace();
            System.exit(1);
            return;
        }

        // Hilfsfunktion zum Rendern des Swift String Arrays
        java.util.function.Function<Set<String>, String> renderSwiftStringArray = (items) -> {
            if (items == null || items.isEmpty()) {
                return "";
            }
            StringBuilder sb = new StringBuilder();
            for (String item : items) {
                sb.append("        \"").append(item).append("\",\n");
            }
            // Entferne das letzte Komma und Zeilenumbruch, falls vorhanden
            String result = sb.toString();
            if (result.endsWith(",\n")) {
                result = result.substring(0, result.length() - 2);
            }
            return result;
        };

        // Rendern des Swift Codes
        String generated = String.format(
                "// Generated file. Do not edit directly.\n" +
                "// Source: src/infra/host-env-security-policy.json\n" +
                "// Regenerate: java GenerateHostEnvSecurityPolicySwift --write\n\n" +
                "import Foundation\n\n" +
                "enum HostEnvSecurityPolicy {\n" +
                "    static let blockedInheritedKeys: Set<String> = [\n" +
                "%s\n" +
                "    ]\n\n" +
                "    static let blockedInheritedPrefixes: [String] = [\n" +
                "%s\n" +
                "    ]\n\n" +
                "    static let blockedKeys: Set<String> = [\n" +
                "%s\n" +
                "    ]\n\n" +
                "    static let blockedOverrideKeys: Set<String> = [\n" +
                "%s\n" +
                "    ]\n\n" +
                "    static let blockedOverridePrefixes: [String] = [\n" +
                "%s\n" +
                "    ]\n\n" +
                "    static let blockedPrefixes: [String] = [\n" +
                "%s\n" +
                "    ]\n" +
                "}\n",
                renderSwiftStringArray.apply(policy.blockedInheritedKeys),
                renderSwiftStringArray.apply(policy.blockedInheritedPrefixes),
                renderSwiftStringArray.apply(policy.blockedKeys),
                renderSwiftStringArray.apply(policy.blockedOverrideKeys != null ? policy.blockedOverrideKeys : new HashSet<>()),
                renderSwiftStringArray.apply(policy.blockedOverridePrefixes != null ? policy.blockedOverridePrefixes : new HashSet<>()),
                renderSwiftStringArray.apply(policy.blockedPrefixes)
        );

        // Prüfen, ob die Datei existiert
        String current = null;
        Path currentPath = Paths.get(outputPath.toString());
        if (Files.exists(currentPath)) {
            try {
                current = new String(Files.readAllBytes(currentPath));
            } catch (IOException e) {
                System.err.println("Error reading output file: " + outputPath);
                e.printStackTrace();
                System.exit(1);
                return;
            }
        }

        if (checkOnly) {
            if (current != null && current.equals(generated)) {
                System.out.println("OK " + Paths.get(repoRoot.toString()).relativize(outputPath));
                System.exit(0);
            }
            System.err.println(
                    "Out of date " + Paths.get(repoRoot.toString()).relativize(outputPath) + ".\n" +
                    "Run: java GenerateHostEnvSecurityPolicySwift --write"
            );
            System.exit(1);
        }

        if (writeMode) {
            if (current == null || !current.equals(generated)) {
                try {
                    Files.write(currentPath, generated.getBytes());
                    System.out.println("Wrote " + Paths.get(repoRoot.toString()).relativize(outputPath));
                } catch (IOException e) {
                    System.err.println("Error writing output file: " + outputPath);
                    e.printStackTrace();
                    System.exit(1);
                }
            }
        }
    }
}
