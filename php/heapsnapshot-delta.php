<?php
// abstraction-provenance: {"artifact_sha256": "2573272091cb1d21d78d9d9bd1c1348268ff1ecaef9025cbbf9cfddd84a5101d", "source_sha256": "d38a1b483644fdcb8d1b3d4826eb7c89f54ac769bf87debab3ab554e0544844f", "target_language": "php"}
// heapsnapshot-delta.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/.agents/skills/openclaw-test-heap-leaks/scripts/heapsnapshot-delta.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function printUsage(): void
{
    fwrite(STDERR, "Usage: php heapsnapshot-delta.php <before.heapsnapshot> <after.heapsnapshot> [--top N] [--min-kb N]\n");
    fwrite(STDERR, "   or: php heapsnapshot-delta.php --lane-dir <dir> [--pid PID] [--top N] [--min-kb N]\n");
}

function fail(string $message): never
{
    fwrite(STDERR, $message . PHP_EOL);
    exit(1);
}

function parseInteger(string $value): int|float
{
    if (preg_match('/^[\s]*([+-]?\d+)/', $value, $matches) !== 1) {
        return NAN;
    }

    $number = (float) $matches[1];
    if (!is_finite($number)) {
        return NAN;
    }

    if ($number >= PHP_INT_MIN && $number <= PHP_INT_MAX) {
        return (int) $number;
    }

    return $number;
}

function parseArgs(array $argv): array
{
    $options = [
        'top' => 30,
        'minKb' => 64,
        'laneDir' => null,
        'pid' => null,
        'files' => [],
    ];

    for ($index = 0; $index < count($argv); $index++) {
        $arg = $argv[$index];
        if ($arg === '--top') {
            $options['top'] = parseInteger($argv[$index + 1] ?? '');
            $index++;
            continue;
        }
        if ($arg === '--min-kb') {
            $options['minKb'] = parseInteger($argv[$index + 1] ?? '');
            $index++;
            continue;
        }
        if ($arg === '--lane-dir') {
            $options['laneDir'] = $argv[$index + 1] ?? null;
            $index++;
            continue;
        }
        if ($arg === '--pid') {
            $options['pid'] = parseInteger($argv[$index + 1] ?? '');
            $index++;
            continue;
        }
        $options['files'][] = $arg;
    }

    if (!is_finite((float) $options['top']) || $options['top'] <= 0) {
        fail('--top must be a positive integer');
    }
    if (!is_finite((float) $options['minKb']) || $options['minKb'] < 0) {
        fail('--min-kb must be a non-negative integer');
    }
    if ($options['pid'] !== null &&
        (!is_finite((float) $options['pid']) || floor((float) $options['pid']) !== (float) $options['pid'] || $options['pid'] <= 0)) {
        fail('--pid must be a positive integer');
    }

    return $options;
}

class JsonStreamScanner
{
    private $stream;
    private string $buffer = '';
    private int $offset = 0;
    private bool $done = false;

    public function __construct(string $filePath)
    {
        $this->stream = @fopen($filePath, 'rb');
        if ($this->stream === false) {
            fail("Unable to open heap snapshot: {$filePath}");
        }
    }

    private function compactBuffer(): void
    {
        if ($this->offset > 65536) {
            $this->buffer = substr($this->buffer, $this->offset);
            $this->offset = 0;
        }
    }

    private function ensureAvailable(int $count = 1): void
    {
        while (!$this->done && strlen($this->buffer) - $this->offset < $count) {
            $next = fread($this->stream, 1024 * 1024);
            if ($next === false || $next === '') {
                $this->done = true;
                break;
            }
            $this->buffer .= $next;
        }
    }

    public function peek(): ?string
    {
        $this->ensureAvailable(1);
        return $this->buffer[$this->offset] ?? null;
    }

    public function next(): ?string
    {
        $this->ensureAvailable(1);
        if ($this->offset >= strlen($this->buffer)) {
            return null;
        }
        $char = $this->buffer[$this->offset];
        $this->offset++;
        $this->compactBuffer();
        return $char;
    }

    public function skipWhitespace(): void
    {
        while (true) {
            $char = $this->peek();
            if ($char === null || !str_contains(" \t\r\n", $char)) {
                return;
            }
            $this->next();
        }
    }

    public function expectChar(string $expected): void
    {
        $char = $this->next();
        if ($char !== $expected) {
            fail('Expected ' . $expected . ' but found ' . ($char ?? '<eof>'));
        }
    }

    public function find(string $sequence): void
    {
        $matched = 0;
        $length = strlen($sequence);
        while (true) {
            $char = $this->next();
            if ($char === null) {
                fail("Could not find {$sequence}");
            }
            if ($char === $sequence[$matched]) {
                $matched++;
                if ($matched === $length) {
                    return;
                }
                continue;
            }
            $matched = $char === $sequence[0] ? 1 : 0;
            if ($matched === $length) {
                return;
            }
        }
    }

    public function readBalancedObject(): string
    {
        $start = $this->next();
        if ($start !== '{') {
            fail('Expected { but found ' . ($start ?? '<eof>'));
        }

        $text = '{';
        $depth = 1;
        $inString = false;
        $escaped = false;

        while ($depth > 0) {
            $char = $this->next();
            if ($char === null) {
                fail('Unexpected EOF while reading JSON object');
            }
            $text .= $char;

            if ($inString) {
                if ($escaped) {
                    $escaped = false;
                } elseif ($char === '\\') {
                    $escaped = true;
                } elseif ($char === '"') {
                    $inString = false;
                }
                continue;
            }

            if ($char === '"') {
                $inString = true;
            } elseif ($char === '{') {
                $depth++;
            } elseif ($char === '}') {
                $depth--;
            }
        }

        return $text;
    }

    public function parseNumberArray(callable $onValue): void
    {
        $this->skipWhitespace();
        $this->expectChar('[');
        $this->skipWhitespace();

        if ($this->peek() === ']') {
            $this->next();
            return;
        }

        $token = '';
        $index = 0;
        $flush = function () use (&$token, &$index, $onValue): void {
            if ($token === '') {
                fail('Unexpected empty number token');
            }
            $value = parseInteger($token);
            if (!is_finite((float) $value)) {
                fail("Invalid numeric token: {$token}");
            }
            $onValue($value, $index);
            $index++;
            $token = '';
        };

        while (true) {
            $char = $this->next();
            if ($char === null) {
                fail('Unexpected EOF while reading number array');
            }
            if ($char === ']') {
                $flush();
                return;
            }
            if ($char === ',') {
                $flush();
                continue;
            }
            if (str_contains(" \t\r\n", $char)) {
                continue;
            }
            $token .= $char;
        }
    }

    public function readJsonString(): string
    {
        $this->expectChar('"');
        $raw = '"';
        $escaped = false;

        while (true) {
            $char = $this->next();
            if ($char === null) {
                fail('Unexpected EOF while reading JSON string');
            }
            $raw .= $char;

            if ($escaped) {
                $escaped = false;
                continue;
            }
            if ($char === '\\') {
                $escaped = true;
                continue;
            }
            if ($char === '"') {
                try {
                    $value = json_decode($raw, true, 512, JSON_THROW_ON_ERROR);
                } catch (JsonException) {
                    fail('Invalid JSON string');
                }
                return $value;
            }
        }
    }

    public function parseStringArray(callable $onValue): void
    {
        $this->skipWhitespace();
        $this->expectChar('[');
        $this->skipWhitespace();

        if ($this->peek() === ']') {
            $this->next();
            return;
        }

        $index = 0;
        while (true) {
            $value = $this->readJsonString();
            $onValue($value, $index);
            $index++;
            $this->skipWhitespace();

            $separator = $this->next();
            if ($separator === ']') {
                return;
            }
            if ($separator !== ',') {
                fail('Expected , or ] but found ' . ($separator ?? '<eof>'));
            }
            $this->skipWhitespace();
        }
    }
}

function parseHeapFilename(string $filePath): ?array
{
    $base = basename($filePath);
    if (preg_match('/^Heap\.(?<stamp>\d{8}\.\d{6})\.(?<pid>\d+)\.0\.(?<seq>\d+)\.heapsnapshot$/u', $base, $match) !== 1) {
        return null;
    }

    return [
        'filePath' => $filePath,
        'pid' => (int) $match['pid'],
        'stamp' => $match['stamp'],
        'sequence' => (int) $match['seq'],
    ];
}

function resolvePair(array $options): array
{
    if ($options['laneDir']) {
        $names = @scandir($options['laneDir']);
        if ($names === false) {
            fail("Unable to read directory: {$options['laneDir']}");
        }

        $entries = [];
        foreach ($names as $name) {
            $entry = parseHeapFilename($options['laneDir'] . DIRECTORY_SEPARATOR . $name);
            if ($entry !== null && ($options['pid'] === null || $entry['pid'] === $options['pid'])) {
                $entries[] = $entry;
            }
        }

        usort($entries, static function (array $left, array $right): int {
            if ($left['pid'] !== $right['pid']) {
                return $left['pid'] <=> $right['pid'];
            }
            if ($left['stamp'] !== $right['stamp']) {
                return strcmp($left['stamp'], $right['stamp']);
            }
            return $left['sequence'] <=> $right['sequence'];
        });

        if (count($entries) === 0) {
            fail("No matching heap snapshots found in {$options['laneDir']}");
        }

        $groups = [];
        foreach ($entries as $entry) {
            $groups[$entry['pid']][] = $entry;
        }

        $candidates = [];
        foreach ($groups as $group) {
            if (count($group) >= 2) {
                $candidates[] = [
                    'pid' => $group[0]['pid'],
                    'before' => $group[0],
                    'after' => $group[count($group) - 1],
                    'count' => count($group),
                ];
            }
        }

        if (count($candidates) === 0) {
            fail("Need at least two snapshots for one PID in {$options['laneDir']}");
        }

        if ($options['pid'] !== null) {
            $chosen = null;
            foreach ($candidates as $candidate) {
                if ($candidate['pid'] === $options['pid']) {
                    $chosen = $candidate;
                    break;
                }
            }
        } else {
            usort($candidates, static fn(array $left, array $right): int =>
                ($right['count'] <=> $left['count']) ?: ($left['pid'] <=> $right['pid'])
            );
            $chosen = $candidates[0] ?? null;
        }

        if (!$chosen) {
            fail("No PID with at least two snapshots matched in {$options['laneDir']}");
        }

        return [
            'before' => $chosen['before']['filePath'],
            'after' => $chosen['after']['filePath'],
            'pid' => $chosen['pid'],
            'snapshotCount' => $chosen['count'],
        ];
    }

    if (count($options['files']) !== 2) {
        printUsage();
        exit(1);
    }

    return [
        'before' => $options['files'][0],
        'after' => $options['files'][1],
        'pid' => null,
        'snapshotCount' => 2,
    ];
}

function parseSnapshotMeta(JsonStreamScanner $scanner): mixed
{
    $scanner->find('"snapshot":');
    $scanner->skipWhitespace();
    $metaObjectText = $scanner->readBalancedObject();

    try {
        $parsed = json_decode($metaObjectText, true, 512, JSON_THROW_ON_ERROR);
    } catch (JsonException) {
        return null;
    }

    return $parsed['meta'] ?? null;
}

function buildSummary(string $filePath): array
{
    $scanner = new JsonStreamScanner($filePath);
    $meta = parseSnapshotMeta($scanner);
    if ($meta === null || !is_array($meta)) {
        fail("Invalid heap snapshot: {$filePath}");
    }

    $nodeFieldCount = count($meta['node_fields'] ?? []);
    $typeNames = $meta['node_types'][0] ?? [];
    $typeIndex = array_search('type', $meta['node_fields'] ?? [], true);
    $nameIndex = array_search('name', $meta['node_fields'] ?? [], true);
    $selfSizeIndex = array_search('self_size', $meta['node_fields'] ?? [], true);

    if ($typeIndex === false || $nameIndex === false || $selfSizeIndex === false || $nodeFieldCount === 0) {
        fail("Unsupported heap snapshot schema: {$filePath}");
    }

    $summaryByIndex = [];
    $nodeCount = 0;
    $currentTypeId = 0;
    $currentNameId = 0;
    $currentSelfSize = 0;

    $scanner->find('"nodes":');
    $scanner->parseNumberArray(function (int|float $value, int $index) use (
        &$summaryByIndex,
        &$nodeCount,
        &$currentTypeId,
        &$currentNameId,
        &$currentSelfSize,
        $nodeFieldCount,
        $typeIndex,
        $nameIndex,
        $selfSizeIndex
    ): void {
        $fieldIndex = $index % $nodeFieldCount;
        if ($fieldIndex === $typeIndex) {
            $currentTypeId = $value;
            return;
        }
        if ($fieldIndex === $nameIndex) {
            $currentNameId = $value;
            return;
        }
        if ($fieldIndex === $selfSizeIndex) {
            $currentSelfSize = $value;
        }
        if ($fieldIndex !== $nodeFieldCount - 1) {
            return;
        }

        $key = $currentTypeId . "\t" . $currentNameId;
        if (!isset($summaryByIndex[$key])) {
            $summaryByIndex[$key] = [
                'typeId' => $currentTypeId,
                'nameId' => $currentNameId,
                'selfSize' => 0,
                'count' => 0,
            ];
        }
        $summaryByIndex[$key]['selfSize'] += $currentSelfSize;
        $summaryByIndex[$key]['count']++;
        $nodeCount++;
    });

    $requiredNameIds = [];
    foreach ($summaryByIndex as $entry) {
        if ($entry['nameId'] >= 0) {
            $requiredNameIds[(string) $entry['nameId']] = true;
        }
    }

    $nameStrings = [];
    $scanner->find('"strings":');
    $scanner->parseStringArray(function (string $value, int $index) use (&$nameStrings, $requiredNameIds): void {
        if (isset($requiredNameIds[(string) $index])) {
            $nameStrings[$index] = $value;
        }
    });

    $summary = [];
    foreach ($summaryByIndex as $entry) {
        $type = $typeNames[$entry['typeId']] ?? 'unknown';
        $name = $nameStrings[$entry['nameId']] ?? '';
        $key = $type . "\t" . $name;
        $summary[$key] = [
            'type' => $type,
            'name' => $name,
            'selfSize' => $entry['selfSize'],
            'count' => $entry['count'],
        ];
    }

    return [
        'nodeCount' => $nodeCount,
        'summary' => $summary,
    ];
}

function formatBytes(int|float $bytes): string
{
    if (abs($bytes) >= 1024 ** 2) {
        return number_format($bytes / (1024 ** 2), 2, '.', '') . ' MiB';
    }
    if (abs($bytes) >= 1024) {
        return number_format($bytes / 1024, 1, '.', '') . ' KiB';
    }
    return (string) $bytes . ' B';
}

function formatDelta(int|float $bytes): string
{
    return ($bytes >= 0 ? '+' : '-') . formatBytes(abs($bytes));
}

function jsLength(string $text): int
{
    if (function_exists('iconv')) {
        $encoded = @iconv('UTF-8', 'UTF-16LE', $text);
        if ($encoded !== false) {
            return intdiv(strlen($encoded), 2);
        }
    }
    return strlen($text);
}

function truncateText(string $text, int $maxLength): string
{
    if (jsLength($text) <= $maxLength) {
        return $text;
    }

    $result = '';
    $units = 0;
    preg_match_all('/./us', $text, $matches);
    foreach ($matches[0] as $character) {
        $characterUnits = jsLength($character);
        if ($units + $characterUnits > $maxLength - 1) {
            break;
        }
        $result .= $character;
        $units += $characterUnits;
    }

    return $result . '…';
}

function padEndJs(string $text, int $length): string
{
    $currentLength = jsLength($text);
    if ($currentLength >= $length) {
        return $text;
    }
    return $text . str_repeat(' ', $length - $currentLength);
}

function padStartJs(string $text, int $length): string
{
    $currentLength = jsLength($text);
    if ($currentLength >= $length) {
        return $text;
    }
    return str_repeat(' ', $length - $currentLength) . $text;
}

function main(): void
{
    $argv = $_SERVER['argv'] ?? [];
    $options = parseArgs(array_slice($argv, 1));
    $pair = resolvePair($options);
    $before = buildSummary($pair['before']);
    $after = buildSummary($pair['after']);
    $minBytes = $options['minKb'] * 1024;

    $rows = [];
    foreach ($after['summary'] as $key => $next) {
        $previous = $before['summary'][$key] ?? ['selfSize' => 0, 'count' => 0];
        $sizeDelta = $next['selfSize'] - $previous['selfSize'];
        $countDelta = $next['count'] - $previous['count'];
        if ($sizeDelta < $minBytes) {
            continue;
        }
        $rows[] = [
            'type' => $next['type'],
            'name' => $next['name'],
            'sizeDelta' => $sizeDelta,
            'countDelta' => $countDelta,
            'afterSize' => $next['selfSize'],
            'afterCount' => $next['count'],
            'order' => count($rows),
        ];
    }

    usort($rows, static function (array $left, array $right): int {
        return ($right['sizeDelta'] <=> $left['sizeDelta'])
            ?: (($right['countDelta'] <=> $left['countDelta']) ?: ($left['order'] <=> $right['order']));
    });

    echo "before: {$pair['before']}\n";
    echo "after:  {$pair['after']}\n";
    if ($pair['pid'] !== null) {
        echo "pid:    {$pair['pid']} ({$pair['snapshotCount']} snapshots found)\n";
    }

    $nodeDelta = $after['nodeCount'] - $before['nodeCount'];
    echo 'nodes:   ' . $before['nodeCount'] . ' -> ' . $after['nodeCount'] . ' (' .
        ($nodeDelta >= 0 ? '+' : '') . $nodeDelta . ")\n";
    echo 'filter:  top=' . $options['top'] . ' min=' . $options['minKb'] . " KiB\n\n";

    if (count($rows) === 0) {
        echo "No entries exceeded the minimum delta.\n";
        return;
    }

    foreach (array_slice($rows, 0, (int) $options['top']) as $row) {
        $countText = 'count ' . ($row['countDelta'] >= 0 ? '+' : '') . $row['countDelta'];
        $name = truncateText($row['name'] !== '' ? $row['name'] : '(empty)', 96);

        echo implode('  ', [
            padStartJs(formatDelta($row['sizeDelta']), 11),
            padStartJs($countText, 10),
            padEndJs($row['type'], 16),
            $name,
        ]) . "\n";
    }
}

main();
