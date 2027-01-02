// abstraction-provenance: {"artifact_sha256": "d89df0ad923e5ea53caa2f3d1d2706da23da2229adc3e6ad503f308b81eea3d9", "source_sha256": "73031e490532b516eb27ac64af28f49c5ebee45278ed3fd9d4540bbbb0269a07", "target_language": "javascript"}
// test_web__responses.py — portiert nach javascript
// Quelle: python, Manager: test_web__responses.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) Twisted Matrix Laboratories.
// See LICENSE for details.

/*
 * The L{_response} module contains constants for all standard HTTP codes, along
 * with a mapping to the corresponding phrases.
 */

import assert from "node:assert";
import { describe, it } from "node:test";
import { string } from "node:string";

import { RESPONSES } from "./_responses.js";

/**
 * All constants besides C{RESPONSES} defined in L{_response} are
 * integers and are keys in C{RESPONSES}.
 */
describe("ResponseTests", () => {
  it("test_constants", () => {
    for (const sym of Object.keys(globalThis)) {
      if (sym === "RESPONSES") {
        continue;
      }
      if (sym.startsWith("_") || sym === sym.toUpperCase()) {
        const val = globalThis[sym];
        assert.strictEqual(typeof val, "number");
        assert.ok(Object.prototype.hasOwnProperty.call(RESPONSES, val));
      }
    }
  });
});
