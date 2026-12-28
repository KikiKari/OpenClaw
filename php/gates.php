<?php
// abstraction-provenance: {"artifact_sha256": "a82ef321bf9f522f58bfefd530d2fc5bd48ba34cedb80484a31e5645f601e024", "source_sha256": "2831a8a242630f9e502bf810a5eba7959a0a033472a3dd6c333bc3178d2227d2", "target_language": "php"}
// gates.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/pr-lib/gates.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
/**
 * Run the prepare push retry gates.
 *
 * @param string $docsOnly Optional flag to indicate if only docs changed (default: 'false')
 */
function run_prepare_push_retry_gates(string $docsOnly = 'false'): void
{
    bootstrapDepsIfNeeded();
    runQuietLogged("pnpm build (lease-retry)", ".local/lease-retry-build.log", "pnpm build");
    runQuietLogged("pnpm check (lease-retry)", ".local/lease-retry-check.log", "pnpm check");

    if ($docsOnly !== "true") {
        runQuietLogged("pnpm test (lease-retry)", ".local/lease-retry-test.log", "pnpm test");
    }
}

/**
 * Prepare gates for a given PR.
 *
 * @param string $pr The PR number
 */
function prepareGates(string $pr): void
{
    enterWorktree($pr, false);

    checkoutPrepBranch($pr);
    bootstrapDepsIfNeeded();
    requireArtifact(".local/pr-meta.env");

    // shellcheck disable=SC1091
    sourceEnvFile(".local/pr-meta.env");

    $changedFiles = trim(exec("git diff --name-only origin/main...HEAD"));
    $changedFiles = $changedFiles === '' ? [] : explode("\n", $changedFiles);

    $nonDocs = [];
    foreach ($changedFiles as $path) {
        $path = trim($path);
        if ($path === '') {
            continue;
        }
        if (!pathIsDocsish($path)) {
            $nonDocs[] = $path;
        }
    }

    $docsOnly = false;
    if (!empty($changedFiles) && empty($nonDocs)) {
        $docsOnly = true;
    }

    $changelogRequired = changelogRequiredForChangedFiles($changedFiles);

    $hasChangelogUpdate = in_array('CHANGELOG.md', $changedFiles, true);

    $unsupportedChangelogFragments = [];
    foreach ($changedFiles as $path) {
        if (preg_match('/^changelog\/fragments\//', $path)) {
            $unsupportedChangelogFragments[] = $path;
        }
    }

    if (!empty($unsupportedChangelogFragments)) {
        echo "Unsupported changelog fragment files detected:\n";
        foreach ($unsupportedChangelogFragments as $file) {
            echo "$file\n";
        }
        echo "Move changelog fragment content into CHANGELOG.md and remove changelog/fragments files.\n";
        exit(1);
    }

    if ($changelogRequired && !$hasChangelogUpdate) {
        echo "Missing changelog update. Add CHANGELOG.md changes.\n";
        exit(1);
    }

    if ($hasChangelogUpdate) {
        normalizePrChangelogEntries($pr);
    }

    if ($changelogRequired) {
        $contrib = getenv('PR_AUTHOR') ?: '';
        validateChangelogMergeHygiene();
        validateChangelogEntryForPr($pr, $contrib);
    } else {
        echo "Changelog not required for this changed-file set.\n";
    }

    $currentHead = trim(exec("git rev-parse HEAD"));
    $previousLastVerifiedHead = '';
    $previousFullGatesHead = '';

    if (file_exists(".local/gates.env") && filesize(".local/gates.env") > 0) {
        sourceEnvFile(".local/gates.env");
        $previousLastVerifiedHead = getenv('LAST_VERIFIED_HEAD_SHA') ?: '';
        $previousFullGatesHead = getenv('FULL_GATES_HEAD_SHA') ?: '';
    }

    $gatesMode = "full";
    $reuseGates = false;

    if ($docsOnly && $previousLastVerifiedHead !== '' && isMergeBaseAncestor($previousLastVerifiedHead, 'HEAD')) {
        $deltaSinceVerified = trim(exec("git diff --name-only {$previousLastVerifiedHead}..HEAD"));
        $deltaFiles = $deltaSinceVerified === '' ? [] : explode("\n", $deltaSinceVerified);
        if (empty($deltaFiles) || fileListIsDocsishOnly($deltaFiles)) {
            $reuseGates = true;
        }
    }

    if ($reuseGates) {
        $gatesMode = "reused_docs_only";
        echo "Docs/changelog-only delta since last verified head $previousLastVerifiedHead; reusing prior gates.\n";
    } else {
        runQuietLogged("pnpm build", ".local/gates-build.log", "pnpm build");
        runQuietLogged("pnpm check", ".local/gates-check.log", "pnpm check");

        if ($docsOnly) {
            $gatesMode = "docs_only";
            echo "Docs-only change detected with high confidence; skipping pnpm test.\n";
        } else {
            $gatesMode = "full";
            $maxWorkers = getenv('OPENCLAW_VITEST_MAX_WORKERS') ?: '4';
            echo "Running pnpm test with OPENCLAW_VITEST_MAX_WORKERS=$maxWorkers.\n";
            runQuietLogged(
                "pnpm test",
                ".local/gates-test.log",
                "env OPENCLAW_VITEST_MAX_WORKERS=$maxWorkers pnpm test"
            );
            $previousFullGatesHead = $currentHead;
        }
    }

    // Security: shell-escape values to prevent command injection when sourced.
    $envContent = "";
    $envContent .= "PR_NUMBER=" . escapeshellarg($pr) . "\n";
    $envContent .= "DOCS_ONLY=" . escapeshellarg($docsOnly ? 'true' : 'false') . "\n";
    $envContent .= "CHANGELOG_REQUIRED=" . escapeshellarg($changelogRequired ? 'true' : 'false') . "\n";
    $envContent .= "GATES_MODE=" . escapeshellarg($gatesMode) . "\n";
    $envContent .= "LAST_VERIFIED_HEAD_SHA=" . escapeshellarg($currentHead) . "\n";
    $envContent .= "FULL_GATES_HEAD_SHA=" . escapeshellarg($previousFullGatesHead) . "\n";
    $envContent .= "GATES_PASSED_AT=" . escapeshellarg(gmdate('Y-m-d\TH:i:s\Z')) . "\n";

    file_put_contents(".local/gates.env", $envContent);

    echo "docs_only=" . ($docsOnly ? 'true' : 'false') . "\n";
    echo "changelog_required=" . ($changelogRequired ? 'true' : 'false') . "\n";
    echo "gates_mode=$gatesMode\n";
    echo "wrote=.local/gates.env\n";
}

// Helper functions (must be implemented elsewhere or stubbed here)

function bootstrapDepsIfNeeded(): void
{
    // Implementation omitted
}

function runQuietLogged(string $label, string $logFile, string $command): void
{
    // Implementation omitted
}

function enterWorktree(string $pr, bool $flag): void
{
    // Implementation omitted
}

function checkoutPrepBranch(string $pr): void
{
    // Implementation omitted
}

function requireArtifact(string $path): void
{
    if (!file_exists($path)) {
        echo "Artifact $path not found.\n";
        exit(1);
    }
}

function sourceEnvFile(string $path): void
{
    if (!file_exists($path)) {
        return;
    }
    $lines = file($path, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);
    foreach ($lines as $line) {
        $line = trim($line);
        if ($line === '' || $line[0] === '#') {
            continue;
        }
        $parts = explode('=', $line, 2);
        if (count($parts) === 2) {
            putenv("$parts[0]=$parts[1]");
        }
    }
}

function pathIsDocsish(string $path): bool
{
    // Example implementation: treat docs/ and README.md as docs
    return preg_match('/^(docs\/|README\.md$)/', $path);
}

function changelogRequiredForChangedFiles(array $changedFiles): bool
{
    // Example implementation: changelog required if any non-docs file changed
    foreach ($changedFiles as $path) {
        $path = trim($path);
        if ($path === '' || pathIsDocsish($path)) {
            continue;
        }
        return true;
    }
    return false;
}

function normalizePrChangelogEntries(string $pr): void
{
    // Implementation omitted
}

function validateChangelogMergeHygiene(): void
{
    // Implementation omitted
}

function validateChangelogEntryForPr(string $pr, string $contrib): void
{
    // Implementation omitted
}

function isMergeBaseAncestor(string $ancestor, string $descendant): bool
{
    $result = trim(exec("git merge-base --is-ancestor $ancestor $descendant 2>&1"));
    return $result === '';
}

function fileListIsDocsishOnly(array $files): bool
{
    foreach ($files as $file) {
        $file = trim($file);
        if ($file === '' || !pathIsDocsish($file)) {
            return false;
        }
    }
    return true;
}
