<?php
// abstraction-provenance: {"artifact_sha256": "85c3b20c4b6fb432c27107583bd905a71fadf0fa789eadbdc3e01d6d8ce3c031", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "php"}
// check-web-fetch-provider-boundaries.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
function collectSourceFileContents($options) {
    $repoRoot = $options['repoRoot'];
    $scanRoots = $options['scanRoots'];
    $scanExtensions = $options['scanExtensions'];
    $ignoredDirNames = $options['ignoredDirNames'];

    $files = [];

    foreach ($scanRoots as $scanRoot) {
        $dir = new RecursiveDirectoryIterator(
            $repoRoot . DIRECTORY_SEPARATOR . $scanRoot,
            RecursiveDirectoryIterator::SKIP_DOTS
        );

        $iterator = new RecursiveIteratorIterator($dir);

        foreach ($iterator as $file) {
            if ($file->isFile()) {
                $relativePath = str_replace($repoRoot . DIRECTORY_SEPARATOR, '', $file->getPathname());
                $pathParts = explode(DIRECTORY_SEPARATOR, $relativePath);
                $dirName = $pathParts[0] ?? '';

                if (in_array($dirName, $ignoredDirNames)) {
                    continue;
                }

                $extension = '.' . pathinfo($file->getFilename(), PATHINFO_EXTENSION);

                if (!in_array($extension, $scanExtensions)) {
                    continue;
                }

                $content = file_get_contents($file->getPathname());

                $files[] = [
                    'relativeFile' => $relativePath,
                    'content' => $content
                ];
            }
        }
    }

    return $files;
}

function collectWebFetchProviderBoundaryViolations() {
    $repoRoot = dirname(__DIR__);
    $scanExtensions = ['.ts', '.js', '.mjs', '.cjs'];
    $ignoredDirNames = [
        '.artifacts',
        '.git',
        '.turbo',
        'build',
        'coverage',
        'dist',
        'extensions',
        'node_modules',
    ];
    $allowedFiles = [
        'src/agents/tools/web-fetch.test-harness.ts',
        'src/config/legacy-web-fetch.ts',
        'src/config/zod-schema.agent-runtime.ts',
        'src/secrets/target-registry-data.ts',
    ];
    $suspiciousPatterns = [
        '/fetchFirecrawlContent/',
        '/firecrawl-fetch-provider\.js/',
        '/createFirecrawlWebFetchProvider/',
        '/providerId:\s*"firecrawl"/',
        '/provider:\s*"firecrawl"/',
        '/id:\s*"firecrawl"/',
    ];

    $violations = [];

    $files = collectSourceFileContents([
        'repoRoot' => $repoRoot,
        'scanRoots' => ['src'],
        'scanExtensions' => $scanExtensions,
        'ignoredDirNames' => $ignoredDirNames
    ]);

    foreach ($files as $fileData) {
        $relativeFile = $fileData['relativeFile'];
        $content = $fileData['content'];

        if (in_array($relativeFile, $allowedFiles) || strpos($relativeFile, '.test.') !== false) {
            continue;
        }

        $lines = preg_split('/\r?\n/', $content);

        foreach ($lines as $index => $line) {
            if (strpos($line, 'firecrawl') === false && strpos($line, 'Firecrawl') === false) {
                continue;
            }

            $hasSuspiciousPattern = false;
            foreach ($suspiciousPatterns as $pattern) {
                if (preg_match($pattern, $line)) {
                    $hasSuspiciousPattern = true;
                    break;
                }
            }

            if (!$hasSuspiciousPattern) {
                continue;
            }

            $violations[] = [
                'file' => $relativeFile,
                'line' => $index + 1,
                'reason' => 'core web-fetch runtime/tooling contains Firecrawl-specific fetch logic'
            ];
        }
    }

    usort($violations, function($a, $b) {
        $fileComparison = strcmp($a['file'], $b['file']);
        if ($fileComparison !== 0) {
            return $fileComparison;
        }
        return $a['line'] - $b['line'];
    });

    return $violations;
}

function main($argv = [], $io = null) {
    $json = in_array('--json', $argv);
    $violations = collectWebFetchProviderBoundaryViolations();

    $writeStdout = function($chunk) use ($io) {
        if ($io && isset($io['stdout']) && is_callable($io['stdout'])) {
            call_user_func($io['stdout'], $chunk);
            return;
        }
        echo $chunk;
    };

    $writeStderr = function($chunk) use ($io) {
        if ($io && isset($io['stderr']) && is_callable($io['stderr'])) {
            call_user_func($io['stderr'], $chunk);
            return;
        }
        fwrite(STDERR, $chunk);
    };

    if ($json) {
        call_user_func($writeStdout, json_encode($violations, JSON_PRETTY_PRINT) . "\n");
    } elseif (count($violations) > 0) {
        foreach ($violations as $violation) {
            call_user_func($writeStderr, "{$violation['file']}:{$violation['line']} {$violation['reason']}\n");
        }
    }

    return count($violations) === 0 ? 0 : 1;
}

// Wenn das Skript direkt aufgerufen wird
if (basename(__FILE__) === basename($_SERVER['SCRIPT_NAME'])) {
    $exitCode = main(isset($_SERVER['argv']) ? array_slice($_SERVER['argv'], 1) : []);
    exit($exitCode);
}
?>
