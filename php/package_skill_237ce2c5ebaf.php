<?php
// abstraction-provenance: {"artifact_sha256": "e837bf8b57e06c1a7a984cb0d824ceea21ee62d149fa86fc97b5bd21f505cfc9", "source_sha256": "f290101073ee6a167f46edadda164d2c88affc03c554135fe101a4e422c44c22", "target_language": "php"}
// package_skill.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/package_skill.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/package_skill.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Skill Packager - Creates a distributable .skill file of a skill folder
 *
 * Usage:
 *     php utils/package_skill.php <path/to/skill-folder> [output-directory]
 *
 * Example:
 *     php utils/package_skill.php skills/public/my-skill
 *     php utils/package_skill.php skills/public/my-skill ./dist
 */

// Include the validation function
require_once 'quick_validate.php';

/**
 * Check if a path is within a root directory
 *
 * @param string $path The path to check
 * @param string $root The root directory
 * @return bool True if path is within root, false otherwise
 */
function _is_within($path, $root) {
    $path = realpath($path);
    $root = realpath($root);
    return strpos($path, $root) === 0;
}

/**
 * Package a skill folder into a .skill file.
 *
 * @param string $skill_path Path to the skill folder
 * @param string|null $output_dir Optional output directory for the .skill file (defaults to current directory)
 * @return string|null Path to the created .skill file, or null if error
 */
function package_skill($skill_path, $output_dir = null) {
    $skill_path = realpath($skill_path);

    // Validate skill folder exists
    if (!$skill_path) {
        echo "[ERROR] Skill folder not found: $skill_path\n";
        return null;
    }

    if (!is_dir($skill_path)) {
        echo "[ERROR] Path is not a directory: $skill_path\n";
        return null;
    }

    // Validate SKILL.md exists
    $skill_md = $skill_path . DIRECTORY_SEPARATOR . "SKILL.md";
    if (!file_exists($skill_md)) {
        echo "[ERROR] SKILL.md not found in $skill_path\n";
        return null;
    }

    // Run validation before packaging
    echo "Validating skill...\n";
    list($valid, $message) = validate_skill($skill_path);
    if (!$valid) {
        echo "[ERROR] Validation failed: $message\n";
        echo "   Please fix the validation errors before packaging.\n";
        return null;
    }
    echo "[OK] $message\n\n";

    // Determine output location
    $skill_name = basename($skill_path);
    if ($output_dir) {
        if (!is_dir($output_dir)) {
            mkdir($output_dir, 0777, true);
        }
        $output_path = realpath($output_dir);
    } else {
        $output_path = getcwd();
    }

    $skill_filename = $output_path . DIRECTORY_SEPARATOR . "$skill_name.skill";

    $EXCLUDED_DIRS = [".git", ".svn", ".hg", "__pycache__", "node_modules"];

    // Create the .skill file (zip format)
    try {
        $zip = new ZipArchive();
        if ($zip->open($skill_filename, ZipArchive::CREATE | ZipArchive::OVERWRITE) !== TRUE) {
            throw new Exception("Could not create zip file");
        }

        // Walk through the skill directory
        $iterator = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($skill_path));
        foreach ($iterator as $file) {
            // Skip directories and symlinks
            if ($file->isDir() || $file->isLink()) {
                continue;
            }

            $filepath = $file->getRealPath();
            $relative_path = substr($filepath, strlen($skill_path) + 1);

            // Check if any part of the path is in excluded directories
            $path_parts = explode(DIRECTORY_SEPARATOR, $relative_path);
            $skip = false;
            foreach ($path_parts as $part) {
                if (in_array($part, $EXCLUDED_DIRS)) {
                    $skip = true;
                    break;
                }
            }
            if ($skip) {
                continue;
            }

            // Security: never follow or package symlinks.
            if (is_link($filepath)) {
                echo "[WARN] Skipping symlink: $filepath\n";
                continue;
            }

            if (!_is_within($filepath, $skill_path)) {
                echo "[ERROR] File escapes skill root: $filepath\n";
                $zip->close();
                unlink($skill_filename);
                return null;
            }

            // If output lives under skill_path, avoid writing archive into itself.
            if (realpath($filepath) === realpath($skill_filename)) {
                echo "[WARN] Skipping output archive: $filepath\n";
                continue;
            }

            // Calculate the relative path within the zip.
            $arcname = $skill_name . DIRECTORY_SEPARATOR . $relative_path;
            $zip->addFile($filepath, $arcname);
            echo "  Added: $arcname\n";
        }

        $zip->close();

        echo "\n[OK] Successfully packaged skill to: $skill_filename\n";
        return $skill_filename;

    } catch (Exception $e) {
        echo "[ERROR] Error creating .skill file: " . $e->getMessage() . "\n";
        return null;
    }
}

/**
 * Main function
 */
function main() {
    global $argv;
    
    if (count($argv) < 2) {
        echo "Usage: php utils/package_skill.php <path/to/skill-folder> [output-directory]\n";
        echo "\nExample:\n";
        echo "  php utils/package_skill.php skills/public/my-skill\n";
        echo "  php utils/package_skill.php skills/public/my-skill ./dist\n";
        exit(1);
    }

    $skill_path = $argv[1];
    $output_dir = count($argv) > 2 ? $argv[2] : null;

    echo "Packaging skill: $skill_path\n";
    if ($output_dir) {
        echo "   Output directory: $output_dir\n";
    }
    echo "\n";

    $result = package_skill($skill_path, $output_dir);

    if ($result) {
        exit(0);
    } else {
        exit(1);
    }
}

main();
