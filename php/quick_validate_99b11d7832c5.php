<?php
// abstraction-provenance: {"artifact_sha256": "b76bbd6e2c5afa45f0ae362db840a4df370e2a6e3c6d309036f000ed310f9ec3", "source_sha256": "3e3cdceba2daa893e260551c8c5f09937f94be1153307185c7fc7c24c0896750", "target_language": "php"}
// quick_validate.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/quick_validate.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/quick_validate.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Quick validation script for skills - minimal version
 */

define('MAX_SKILL_NAME_LENGTH', 64);

function extractFrontmatter(string $content): ?string {
    $lines = explode("\n", $content);
    if (empty($lines) || trim($lines[0]) !== "---") {
        return null;
    }
    for ($i = 1; $i < count($lines); $i++) {
        if (trim($lines[$i]) === "---") {
            return implode("\n", array_slice($lines, 1, $i - 1));
        }
    }
    return null;
}

function parseSimpleFrontmatter(string $frontmatterText): ?array {
    /**
     * Minimal fallback parser used when PyYAML is unavailable.
     * Supports simple `key: value` mappings used by SKILL.md frontmatter.
     */
    $parsed = [];
    $currentKey = null;
    $lines = explode("\n", $frontmatterText);
    foreach ($lines as $rawLine) {
        $stripped = trim($rawLine);
        if ($stripped === '' || strpos($stripped, '#') === 0) {
            continue;
        }

        $isIndented = $rawLine[0] === ' ' || $rawLine[0] === "\t";
        if ($isIndented) {
            if ($currentKey === null) {
                return null;
            }
            $currentValue = $parsed[$currentKey];
            $parsed[$currentKey] = $currentValue . "\n" . $stripped;
            continue;
        }

        if (strpos($stripped, ':') === false) {
            return null;
        }
        $parts = explode(':', $stripped, 2);
        $key = trim($parts[0]);
        $value = trim($parts[1]);
        if ($key === '') {
            return null;
        }
        if ((substr($value, 0, 1) === '"' && substr($value, -1) === '"') ||
            (substr($value, 0, 1) === "'" && substr($value, -1) === "'")) {
            $value = substr($value, 1, -1);
        }
        $parsed[$key] = $value;
        $currentKey = $key;
    }
    return $parsed;
}

function validateSkill($skillPath): array {
    /** Basic validation of a skill */
    $skillPath = realpath($skillPath);
    if ($skillPath === false) {
        return [false, "Invalid skill path"];
    }

    $skillMd = $skillPath . '/SKILL.md';
    if (!file_exists($skillMd)) {
        return [false, "SKILL.md not found"];
    }

    $content = @file_get_contents($skillMd);
    if ($content === false) {
        return [false, "Could not read SKILL.md"];
    }

    $frontmatterText = extractFrontmatter($content);
    if ($frontmatterText === null) {
        return [false, "Invalid frontmatter format"];
    }

    // Check if Symfony YAML or another YAML parser is available via Composer
    $frontmatter = null;
    if (function_exists('yaml_parse')) {
        $frontmatter = yaml_parse($frontmatterText);
        if (!is_array($frontmatter)) {
            return [false, "Frontmatter must be a YAML dictionary"];
        }
    } else {
        $frontmatter = parseSimpleFrontmatter($frontmatterText);
        if ($frontmatter === null) {
            return [false, "Invalid YAML in frontmatter: unsupported syntax without YAML parser installed"];
        }
    }

    $allowedProperties = ["name", "description", "license", "allowed-tools", "metadata"];
    $unexpectedKeys = array_diff(array_keys($frontmatter), $allowedProperties);
    if (!empty($unexpectedKeys)) {
        $allowed = implode(", ", $allowedProperties);
        $unexpected = implode(", ", $unexpectedKeys);
        return [false, "Unexpected key(s) in SKILL.md frontmatter: $unexpected. Allowed properties are: $allowed"];
    }

    if (!array_key_exists('name', $frontmatter)) {
        return [false, "Missing 'name' in frontmatter"];
    }
    if (!array_key_exists('description', $frontmatter)) {
        return [false, "Missing 'description' in frontmatter"];
    }

    $name = $frontmatter['name'] ?? '';
    if (!is_string($name)) {
        return [false, "Name must be a string, got " . gettype($name)];
    }
    $name = trim($name);
    if ($name !== '') {
        if (!preg_match('/^[a-z0-9-]+$/', $name)) {
            return [false, "Name '$name' should be hyphen-case (lowercase letters, digits, and hyphens only)"];
        }
        if (str_starts_with($name, '-') || str_ends_with($name, '-') || strpos($name, '--') !== false) {
            return [false, "Name '$name' cannot start/end with hyphen or contain consecutive hyphens"];
        }
        if (strlen($name) > MAX_SKILL_NAME_LENGTH) {
            return [false, "Name is too long (" . strlen($name) . " characters). Maximum is " . MAX_SKILL_NAME_LENGTH . " characters."];
        }
    }

    $description = $frontmatter['description'] ?? '';
    if (!is_string($description)) {
        return [false, "Description must be a string, got " . gettype($description)];
    }
    $description = trim($description);
    if ($description !== '') {
        if (strpos($description, '<') !== false || strpos($description, '>') !== false) {
            return [false, "Description cannot contain angle brackets (< or >)"];
        }
        if (strlen($description) > 1024) {
            return [false, "Description is too long (" . strlen($description) . " characters). Maximum is 1024 characters."];
        }
    }

    return [true, "Skill is valid!"];
}

if (php_sapi_name() !== 'cli') {
    die("This script can only be run from the command line.\n");
}

if ($argc !== 2) {
    echo "Usage: php quick_validate.php <skill_directory>\n";
    exit(1);
}

[$valid, $message] = validateSkill($argv[1]);
echo $message . "\n";
exit($valid ? 0 : 1);
