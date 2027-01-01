#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "dba9c9ca66ba836bfac5de9850bf5d2c031e4a5800c778e8ae6d1e3a92731f63", "source_sha256": "386d703ca39aca4f4bc18f9c4142a1633abfc07335fde5a8396c894e33f9e954", "target_language": "python"}
# test-unit-fast-audit.mjs — portiert nach python
# Quelle: javascript, Manager: test-unit-fast-audit.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

"""Audit of unit-fast test routing."""

from __future__ import annotations

import json
import sys
from collections import Counter
from pathlib import Path

from .test.vitest.vitest_unit_fast_paths import (
    collect_broad_unit_fast_test_candidates,
    collect_unit_fast_test_file_analysis,
    collect_unit_fast_test_candidates,
    unit_fast_test_files,
)

args = set(sys.argv[2:])
json_output = "--json" in args
scope = "broad" if "--broad" in args else "current"

analysis = collect_unit_fast_test_file_analysis(Path.cwd(), scope=scope)
rejected = [entry for entry in analysis if not entry.unit_fast]
reason_counts = Counter(
    reason
    for entry in rejected
    for reason in entry.reasons
)
candidate_count = (
    len(collect_broad_unit_fast_test_candidates(Path.cwd()))
    if scope == "broad"
    else len(collect_unit_fast_test_candidates(Path.cwd()))
)
unit_fast_count = sum(1 for entry in analysis if entry.unit_fast)

if json_output:
    print(
        json.dumps(
            {
                "candidates": candidate_count,
                "unitFast": unit_fast_count,
                "routed": len(unit_fast_test_files),
                "rejected": len(rejected),
                "reasonCounts": {
                    reason: count
                    for reason, count in sorted(
                        reason_counts.items(),
                        key=lambda item: (item[1], item[0]),
                    )
                },
                "scope": scope,
                "files": analysis,
            },
            indent=2,
        ),
    )
    sys.exit(0)

print(
    "\n".join(
        [
            (
                f"[test-unit-fast-audit] scope={scope} candidates={len(analysis)} "
                f"unitFast={unit_fast_count} routed={len(unit_fast_test_files)} "
                f"rejected={len(rejected)}"
            ),
            (
                "[test-unit-fast-audit] broad unit-fast candidates are not routed "
                "automatically"
                if scope == "broad"
                else ""
            ),
            "",
            "Rejected reasons:",
            *[
                f"  {count:4d} {reason}"
                for reason, count in sorted(
                    reason_counts.items(),
                    key=lambda item: (-item[1], item[0]),
                )
            ],
        ]
    )
)
