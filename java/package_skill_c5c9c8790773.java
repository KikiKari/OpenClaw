// abstraction-provenance: {"artifact_sha256": "58df3c20920c0f058f489f986651c0a68764283ca672ed46f02ba5bb751f7479", "source_sha256": "f290101073ee6a167f46edadda164d2c88affc03c554135fe101a4e422c44c22", "target_language": "java"}
// package_skill.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/package_skill.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/package_skill.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.util.zip.*;
import java.util.HashSet;
import java.util.Set;

/**
 * Skill Packager - Creates a distributable .skill file of a skill folder
 *
 * Usage:
 *     java PackageSkill <path/to/skill-folder> [output-directory]
 *
 * Example:
 *     java PackageSkill skills/public/my-skill
 *     java PackageSkill skills/public/my-skill ./dist
 */
public class PackageSkill {
    
    private static final Set<String> EXCLUDED_DIRS = new HashSet<>();
    
    static {
        EXCLUDED_DIRS.add(".git");
        EXCLUDED_DIRS.add(".svn");
        EXCLUDED_DIRS.add(".hg");
        EXCLUDED_DIRS.add("__pycache__");
        EXCLUDED_DIRS.add("node_modules");
    }
    
    /**
     * Check if path is within root directory
     */
    private static boolean isWithin(Path path, Path root) {
        try {
            path.toRealPath().relativize(root.toRealPath());
            return true;
        } catch (Exception e) {
            return false;
        }
    }
    
    /**
     * Package a skill folder into a .skill file.
     *
     * @param skillPath Path to the skill folder
     * @param outputDir Optional output directory for the .skill file (defaults to current directory)
     * @return Path to the created .skill file, or null if error
     */
    public static Path packageSkill(String skillPath, String outputDir) {
        Path skillPathObj = Paths.get(skillPath).toAbsolutePath().normalize();
        
        // Validate skill folder exists
        if (!Files.exists(skillPathObj)) {
            System.out.println("[ERROR] Skill folder not found: " + skillPathObj);
            return null;
        }
        
        if (!Files.isDirectory(skillPathObj)) {
            System.out.println("[ERROR] Path is not a directory: " + skillPathObj);
            return null;
        }
        
        // Validate SKILL.md exists
        Path skillMd = skillPathObj.resolve("SKILL.md");
        if (!Files.exists(skillMd)) {
            System.out.println("[ERROR] SKILL.md not found in " + skillPathObj);
            return null;
        }
        
        // Run validation before packaging
        System.out.println("Validating skill...");
        ValidationResult validationResult = QuickValidate.validateSkill(skillPathObj.toString());
        if (!validationResult.isValid()) {
            System.out.println("[ERROR] Validation failed: " + validationResult.getMessage());
            System.out.println("   Please fix the validation errors before packaging.");
            return null;
        }
        System.out.println("[OK] " + validationResult.getMessage() + "\n");
        
        // Determine output location
        String skillName = skillPathObj.getFileName().toString();
        Path outputPath;
        if (outputDir != null) {
            outputPath = Paths.get(outputDir).toAbsolutePath().normalize();
            try {
                Files.createDirectories(outputPath);
            } catch (IOException e) {
                System.out.println("[ERROR] Could not create output directory: " + e.getMessage());
                return null;
            }
        } else {
            outputPath = Paths.get("").toAbsolutePath();
        }
        
        Path skillFilename = outputPath.resolve(skillName + ".skill");
        
        // Create the .skill file (zip format)
        try (ZipOutputStream zipOut = new ZipOutputStream(new FileOutputStream(skillFilename.toFile()))) {
            // Walk through the skill directory
            Files.walkFileTree(skillPathObj, new SimpleFileVisitor<Path>() {
                @Override
                public FileVisitResult visitFile(Path file, BasicFileAttributes attrs) throws IOException {
                    // Security: never follow or package symlinks.
                    if (Files.isSymbolicLink(file)) {
                        System.out.println("[WARN] Skipping symlink: " + file);
                        return FileVisitResult.CONTINUE;
                    }
                    
                    Path relativePath = skillPathObj.relativize(file);
                    String[] relParts = relativePath.toString().split("[/\\\\]");
                    for (String part : relParts) {
                        if (EXCLUDED_DIRS.contains(part)) {
                            return FileVisitResult.CONTINUE;
                        }
                    }
                    
                    Path resolvedFile = file.toAbsolutePath().normalize();
                    if (!isWithin(resolvedFile, skillPathObj)) {
                        System.out.println("[ERROR] File escapes skill root: " + file);
                        throw new IOException("File escapes skill root");
                    }
                    
                    // If output lives under skill_path, avoid writing archive into itself.
                    if (resolvedFile.equals(skillFilename.toAbsolutePath().normalize())) {
                        System.out.println("[WARN] Skipping output archive: " + file);
                        return FileVisitResult.CONTINUE;
                    }
                    
                    // Calculate the relative path within the zip.
                    Path arcname = Paths.get(skillName).resolve(relativePath);
                    ZipEntry zipEntry = new ZipEntry(arcname.toString().replace("\\", "/"));
                    zipOut.putNextEntry(zipEntry);
                    
                    try (FileInputStream fis = new FileInputStream(file.toFile())) {
                        byte[] buffer = new byte[1024];
                        int length;
                        while ((length = fis.read(buffer)) >= 0) {
                            zipOut.write(buffer, 0, length);
                        }
                    }
                    
                    System.out.println("  Added: " + arcname);
                    return FileVisitResult.CONTINUE;
                }
                
                @Override
                public FileVisitResult preVisitDirectory(Path dir, BasicFileAttributes attrs) throws IOException {
                    String dirName = dir.getFileName().toString();
                    if (EXCLUDED_DIRS.contains(dirName)) {
                        return FileVisitResult.SKIP_SUBTREE;
                    }
                    return FileVisitResult.CONTINUE;
                }
            });
            
            System.out.println("\n[OK] Successfully packaged skill to: " + skillFilename);
            return skillFilename;
            
        } catch (Exception e) {
            System.out.println("[ERROR] Error creating .skill file: " + e.getMessage());
            e.printStackTrace();
            return null;
        }
    }
    
    public static void main(String[] args) {
        if (args.length < 1) {
            System.out.println("Usage: java PackageSkill <path/to/skill-folder> [output-directory]");
            System.out.println("\nExample:");
            System.out.println("  java PackageSkill skills/public/my-skill");
            System.out.println("  java PackageSkill skills/public/my-skill ./dist");
            System.exit(1);
        }
        
        String skillPath = args[0];
        String outputDir = args.length > 1 ? args[1] : null;
        
        System.out.println("Packaging skill: " + skillPath);
        if (outputDir != null) {
            System.out.println("   Output directory: " + outputDir);
        }
        System.out.println();
        
        Path result = packageSkill(skillPath, outputDir);
        
        if (result != null) {
            System.exit(0);
        } else {
            System.exit(1);
        }
    }
}
