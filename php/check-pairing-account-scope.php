<?php
// abstraction-provenance: {"artifact_sha256": "4ec7cdd60fcfe5040045e37f3598d16fbd78c6641bc794ef23188112b1ba67f0", "source_sha256": "03602fb41765aad7878e52af85d1c4c5a8d1d8a752b53a46602deb38e8783f73", "target_language": "php"}
// check-pairing-account-scope.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-pairing-account-scope.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . '/lib/pairing-guard-context.php';
require_once __DIR__ . '/lib/ts-guard-utils.php';

$context = createPairingGuardContext(__FILE__);
$repoRoot = $context['repoRoot'];
$sourceRoots = $context['sourceRoots'];

function isUndefinedLikeExpression($node) {
    if (isset($node->kind) && $node->kind === 'Identifier' && isset($node->text) && $node->text === 'undefined') {
        return true;
    }
    return isset($node->kind) && $node->kind === 'NullKeyword';
}

function hasRequiredAccountIdProperty($node) {
    if (!isset($node->kind) || $node->kind !== 'ObjectLiteralExpression') {
        return false;
    }
    
    if (!isset($node->properties)) {
        return false;
    }
    
    foreach ($node->properties as $property) {
        if (isset($property->kind) && $property->kind === 'ShorthandPropertyAssignment' && 
            isset($property->name->text) && $property->name->text === 'accountId') {
            return true;
        }
        
        if (!isset($property->kind) || $property->kind !== 'PropertyAssignment') {
            continue;
        }
        
        $propertyName = getPropertyNameText($property->name);
        if ($propertyName !== 'accountId') {
            continue;
        }
        
        if (isUndefinedLikeExpression($property->initializer)) {
            return false;
        }
        
        return true;
    }
    
    return false;
}

function findViolations($content, $filePath) {
    // Da wir keinen TypeScript-Parser für PHP haben, simulieren wir das Verhalten
    // Dies ist eine vereinfachte Implementierung, die auf String-Parsing basiert
    
    $lines = explode("\n", $content);
    $violations = [];
    $lineNumber = 0;
    
    foreach ($lines as $line) {
        $lineNumber++;
        
        // Suche nach readChannelAllowFromStore Aufrufen ohne expliziten accountId Parameter
        if (preg_match('/\b(readChannelAllowFromStore\s*\([^,()]*,[^,()]*,\s*(undefined|null|)\s*\))/', $line, $matches)) {
            $violations[] = [
                'line' => $lineNumber,
                'reason' => 'readChannelAllowFromStore call must pass explicit accountId as 3rd arg'
            ];
        }
        // Suche nach legacy Funktionen
        elseif (preg_match('/\b(readLegacyChannelAllowFromStore|readLegacyChannelAllowFromStoreSync)\s*\(/', $line, $matches)) {
            $violations[] = [
                'line' => $lineNumber,
                'reason' => $matches[1] . ' is legacy-only; use account-scoped readChannelAllowFromStore* APIs'
            ];
        }
        // Suche nach upsertChannelPairingRequest ohne accountId
        elseif (preg_match('/\bupsertChannelPairingRequest\s*\(\s*\{[^}]*\}\s*\)/', $line, $matches)) {
            // Prüfe ob accountId Property vorhanden ist
            if (!preg_match('/["\']?accountId["\']?\s*:/', $matches[0]) || 
                preg_match('/["\']?accountId["\']?\s*:\s*(undefined|null)/', $matches[0])) {
                $violations[] = [
                    'line' => $lineNumber,
                    'reason' => 'upsertChannelPairingRequest call must include accountId in params'
                ];
            }
        }
        // Spezialfall: upsertChannelPairingRequest mit shorthand accountId
        elseif (preg_match('/\bupsertChannelPairingRequest\s*\(\s*\{[^}]*accountId[^}]*\}/', $line) && 
               !preg_match('/accountId\s*:/', $line)) {
            // Shorthand property gefunden - dies ist gültig
            continue;
        }
        // Weitere Fälle abfangen
        elseif (preg_match('/\bupsertChannelPairingRequest\s*\([^)]*\)/', $line) && 
               !preg_match('/accountId\s*:/', $line) && 
               !preg_match('/\baccountId\b/', $line)) {
            $violations[] = [
                'line' => $lineNumber,
                'reason' => 'upsertChannelPairingRequest call must include accountId in params'
            ];
        }
    }
    
    return $violations;
}

function main() {
    global $sourceRoots, $repoRoot;
    
    $violations = collectFileViolations([
        'sourceRoots' => $sourceRoots,
        'repoRoot' => $repoRoot,
        'findViolations' => 'findViolations'
    ]);
    
    if (count($violations) === 0) {
        return;
    }
    
    fwrite(STDERR, "Found unscoped pairing-store calls:\n");
    foreach ($violations as $violation) {
        fwrite(STDERR, "- {$violation['path']}:{$violation['line']} ({$violation['reason']})\n");
    }
    exit(1);
}

// Führe main nur aus wenn das Skript direkt aufgerufen wird
if (basename(__FILE__) === basename($_SERVER['SCRIPT_NAME'])) {
    main();
}
?>
