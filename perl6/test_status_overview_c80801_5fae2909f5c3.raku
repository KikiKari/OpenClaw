#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "091b4bac8c57817cfdd5a66c78ba1756770de8ca4d59a5d37f8d51c91a3c7e8f", "source_sha256": "c80801eb825df64ff194d64ed5aefbeb225a5cf882e41880cd31411c0bdf6763", "target_language": "perl6"}
# test_status_overview.cjs — portiert nach perl6
# Quelle: javascript, Projects@TikTok-Live-Companion:plugin-source/scripts/test_status_overview.cjs
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

my $javascript-test = $?FILE.IO.parent.add('test_status_overview.cjs');

die "Die ursprüngliche JavaScript-Testdatei wurde nicht gefunden: $javascript-test\n"
    unless $javascript-test.e;

my $process = run 'node', '--test', $javascript-test.Str;
exit $process.exitcode;
