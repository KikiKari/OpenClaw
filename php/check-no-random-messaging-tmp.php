<?php
// abstraction-provenance: {"artifact_sha256": "cdc1e8e1e5b375249948d7183f6a975a87a73d9166585b40c3b6c1b41be51a54", "source_sha256": "290dec5062f0c8675bc7304f9c93475a3e9667ed53e93894c5bc66f40e5ae5df", "target_language": "php"}
// check-no-random-messaging-tmp.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-random-messaging-tmp.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . "/lib/bundled-plugin-paths.php";
require_once __DIR__ . "/lib/callsite-guard.php";
require_once __DIR__ . "/lib/ts-guard-utils.php";

$messagingTmpdirGuardSourceRoots = [
    "src/channels",
    "src/infra/outbound",
    "src/line",
    "src/media",
    "src/media-understanding",
    "extensions",
];

$allowedRelativePaths = [
    bundledPluginFile("feishu", "src/dedup.ts")
];

function collectOsTmpdirImports($sourceFile) {
    $osModuleSpecifiers = ["node:os", "os"];
    $osNamespaceOrDefault = [];
    $namedTmpdir = [];

    foreach ($sourceFile->statements as $statement) {
        if (!($statement instanceof ImportDeclaration)) {
            continue;
        }

        if (!$statement->importClause || !($statement->moduleSpecifier instanceof StringLiteral)) {
            continue;
        }

        if (!in_array($statement->moduleSpecifier->text, $osModuleSpecifiers)) {
            continue;
        }

        $clause = $statement->importClause;

        if ($clause->name) {
            $osNamespaceOrDefault[] = $clause->name->text;
        }

        if (!$clause->namedBindings) {
            continue;
        }

        if ($clause->namedBindings instanceof NamespaceImport) {
            $osNamespaceOrDefault[] = $clause->namedBindings->name->text;
            continue;
        }

        if ($clause->namedBindings instanceof NamedImports) {
            foreach ($clause->namedBindings->elements as $element) {
                $propertyName = $element->propertyName ? $element->propertyName->text : $element->name->text;
                if ($propertyName === "tmpdir") {
                    $namedTmpdir[] = $element->name->text;
                }
            }
        }
    }

    return [
        "osNamespaceOrDefault" => array_unique($osNamespaceOrDefault),
        "namedTmpdir" => array_unique($namedTmpdir)
    ];
}

function findMessagingTmpdirCallLines($content, $fileName = "source.ts") {
    global $ts;
    
    $sourceFile = $ts->createSourceFile($fileName, $content, ScriptTarget::Latest, true);
    $imports = collectOsTmpdirImports($sourceFile);
    $osNamespaceOrDefault = $imports["osNamespaceOrDefault"];
    $namedTmpdir = $imports["namedTmpdir"];

    return collectCallExpressionLines($ts, $sourceFile, function($node) use ($osNamespaceOrDefault, $namedTmpdir) {
        global $ts;
        
        $callee = unwrapExpression($node->expression);

        if (
            $callee instanceof PropertyAccessExpression &&
            $callee->name->text === "tmpdir" &&
            $callee->expression instanceof Identifier &&
            in_array($callee->expression->text, $osNamespaceOrDefault)
        ) {
            return $callee;
        }

        return ($callee instanceof Identifier && in_array($callee->text, $namedTmpdir)) ? $callee : null;
    });
}

function main() {
    global $messagingTmpdirGuardSourceRoots, $allowedRelativePaths;
    
    runCallsiteGuard([
        "sourceRoots" => $messagingTmpdirGuardSourceRoots,
        "findCallLines" => "findMessagingTmpdirCallLines",
        "skipRelativePath" => function($relativePath) use ($allowedRelativePaths) {
            return in_array($relativePath, $allowedRelativePaths);
        },
        "header" => "Found os.tmpdir()/tmpdir() usage in messaging/channel runtime sources:",
        "footer" => "Use resolvePreferredOpenClawTmpDir() or plugin-sdk temp helpers instead of host tmp defaults.",
        "sortViolations" => false
    ]);
}

runAsScript(__FILE__, "main");

?>
