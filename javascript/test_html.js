// abstraction-provenance: {"artifact_sha256": "b4f2a4e379ff745e38f3f38970982e21c6ed98fd6d2ab43383ce9803fffb9d7e", "source_sha256": "c981f687c15f370efa33270b805128f9f17b37982b1c8a569c12a1c68e8110c2", "target_language": "javascript"}
// test_html.py — portiert nach javascript
// Quelle: python, Manager: test_html.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) Twisted Matrix Laboratories.
// See LICENSE for details.

"use strict";
const assert = require("node:assert");
const { DeprecationWarning } = require("node:util");

const html = require("twisted.web.html");

class WebHtmlTests {
  constructor() {
    this._warningsShown = [];
  }

  // eslint-disable-next-line no-unused-vars
  test_deprecation() {
    // Unit tests for L{twisted.web.html}.
    const assertDeprecationWarningOf = (method) => {
      // Check that a deprecation warning is present.
      this._warningsShown = [];
      assert.strictEqual(this._warningsShown.length, 1);
      assert.strictEqual(this._warningsShown[0].category, DeprecationWarning);
      assert.strictEqual(
        this._warningsShown[0].message,
        `twisted.web.html.${method} was deprecated in Twisted 15.3.0; ` +
          "please use twisted.web.template instead",
      );
    };

    html.PRE("");
    assertDeprecationWarningOf("PRE");

    html.UL([]);
    assertDeprecationWarningOf("UL");

    html.linkList([]);
    assertDeprecationWarningOf("linkList");

    html.output(() => {
      // No-op.
    });
    assertDeprecationWarningOf("output");
  }
}

const tests = new WebHtmlTests();
tests.test_deprecation();
assert.deepStrictEqual(tests._warningsShown, []);
