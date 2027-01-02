#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "5767c92256ff0f8e7cce7b047a24d802306ff938902b82dff47125de7bf9e9c5", "source_sha256": "360f563b8321d9b5bfcb01ea0629117763c95fded9a3b17bbe2900ba051f5762", "target_language": "javascript"}
// test_htmlizer.py — portiert nach javascript
// Quelle: python, Manager: test_htmlizer.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) Twisted Matrix Laboratories.
// See LICENSE for details.

/**
 * Tests for the HTMLizer filter.
 */

import assert from "node:assert/strict";
import { Readable, Writable } from "node:stream";
import { test } from "node:test";

import { filter } from "./htmlizer.js";

async function filteredOutput(inputBytes) {
  const input = Readable.from(inputBytes.length === 0 ? [] : [inputBytes]);
  const chunks = [];
  const output = new Writable({
    write(chunk, encoding, callback) {
      chunks.push(Buffer.from(chunk));
      callback();
    },
  });

  await filter(input, output);
  return Buffer.concat(chunks);
}

test("empty input", async () => {
  // An empty input file produces a pre tag containing only an end marker.
  const output = await filteredOutput(Buffer.alloc(0));

  assert.deepEqual(
    output,
    Buffer.from('<pre><span class="py-src-endmarker"></span></pre>\n'),
  );
});

test("variable access", async () => {
  // A variable access is wrapped in a py-src-variable span.
  const output = await filteredOutput(Buffer.from("foo\n"));

  assert.deepEqual(
    output,
    Buffer.from(
      '<pre><span class="py-src-variable">foo</span>' +
        '<span class="py-src-newline">\n' +
        '</span><span class="py-src-endmarker"></span></pre>\n',
    ),
  );
});
