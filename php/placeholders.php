<?php
// abstraction-provenance: {"artifact_sha256": "4e6cfd7e5549c1b6e936150a60f8e81216f5fdb67a4331bc55b04a42c6370f4d", "source_sha256": "29d2e21ac4534f07cf98551e0c0155ed77ed0feeff6865d1958ea81545634e11", "target_language": "php"}
// placeholders.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/placeholders.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
class PlaceholderState
{
    private const PLACEHOLDER_RE = '/__OC_I18N_\d+__/';

    private int $counter;
    private array $used;

    public function __construct(string $text)
    {
        $this->used = [];
        preg_match_all(self::PLACEHOLDER_RE, $text, $matches);
        foreach ($matches[0] as $hit) {
            $this->used[$hit] = true;
        }
        $this->counter = 900000;
    }

    public function next(): string
    {
        while (true) {
            $candidate = sprintf('__OC_I18N_%d__', $this->counter);
            $this->counter++;
            if (isset($this->used[$candidate])) {
                continue;
            }
            $this->used[$candidate] = true;
            return $candidate;
        }
    }
}
