<?php
// abstraction-provenance: {"artifact_sha256": "106bb78ab64b8a7caacbb10aaf8d0c2c92fa56b2c8f144ab308be6c70de42bf4", "source_sha256": "b77d7ac77e305afea60b0aa9579426471649732bc9d7cb3bce3f14575d0d0bb6", "target_language": "php"}
// check-no-raw-window-open.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-window-open.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . '/lib/ts-guard-utils.php';

$repoRoot = resolveRepoRoot(__FILE__);
$uiSourceDir = $repoRoot . '/ui/src/ui';
$allowedCallsites = [
    $uiSourceDir . '/open-external-url.ts'
];

function asPropertyAccess($expression) {
    if (isPropertyAccessExpression($expression)) {
        return $expression;
    }
    if (function_exists('isPropertyAccessChain') && isPropertyAccessChain($expression)) {
        return $expression;
    }
    return null;
}

function isRawWindowOpenCall($expression) {
    $propertyAccess = asPropertyAccess(unwrapExpression($expression));
    if (!$propertyAccess || $propertyAccess->name->text !== 'open') {
        return false;
    }

    $receiver = unwrapExpression($propertyAccess->expression);
    return isIdentifier($receiver) && ($receiver->text === 'window' || $receiver->text === 'globalThis');
}

function findRawWindowOpenLines($content, $fileName = 'source.ts') {
    $sourceFile = createSourceFile($fileName, $content);
    $lines = [];

    $visit = function($node) use (&$visit, &$lines, $sourceFile) {
        if (isCallExpression($node) && isRawWindowOpenCall($node->expression)) {
            $lines[] = toLine($sourceFile, $node->expression);
        }
        forEachChild($node, $visit);
    };

    $visit($sourceFile);
    return $lines;
}

function main() {
    global $uiSourceDir, $repoRoot, $allowedCallsites;

    $files = collectTypeScriptFiles($uiSourceDir, [
        'extraTestSuffixes' => ['.browser.test.ts', '.node.test.ts'],
        'ignoreMissing' => true
    ]);
    
    $violations = [];

    foreach ($files as $filePath) {
        if (in_array($filePath, $allowedCallsites)) {
            continue;
        }

        $content = file_get_contents($filePath);
        if ($content === false) {
            continue;
        }
        
        $lines = findRawWindowOpenLines($content, $filePath);
        foreach ($lines as $line) {
            $relPath = str_replace($repoRoot . '/', '', $filePath);
            $violations[] = "$relPath:$line";
        }
    }

    if (count($violations) === 0) {
        return;
    }

    fwrite(STDERR, "Found raw window.open usage outside safe helper:\n");
    foreach ($violations as $violation) {
        fwrite(STDERR, "- $violation\n");
    }
    fwrite(STDERR, "Use openExternalUrlSafe(...) from ui/src/ui/open-external-url.ts instead.\n");
    exit(1);
}

runAsScript(__FILE__, 'main');

?>
