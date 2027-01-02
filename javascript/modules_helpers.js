#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "327cccd0bd2e0ff861888a91c7cfc881731e4e89a56d06364148dab39e4d67aa", "source_sha256": "8d70341b25fa169542e6ceba710939ff99fe66b0f7b75daea5bc9871af52bbf0", "target_language": "javascript"}
// modules_helpers.py — portiert nach javascript
// Quelle: python, Manager: modules_helpers.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// Copyright (c) Twisted Matrix Laboratories.
// See LICENSE for details.

/**
 * Facilities for helping test code which interacts with Python's module system
 * to load code.
 */

const fs = require('fs');
const path = require('path');

// A minimal FilePath implementation, mimicking twisted.python.filepath.FilePath
class FilePath {
  constructor(pathStr) {
    this.path = pathStr;
  }

  child(name) {
    return new FilePath(path.join(this.path, name));
  }

  makedirs() {
    fs.mkdirSync(this.path, { recursive: true });
  }

  setContent(content) {
    fs.writeFileSync(this.path, content);
  }

  toString() {
    return this.path;
  }
}

// A stand-in for Python's sys module, providing path and modules.
const sys = {
  path: [],
  modules: new Map(),
};

class TwistedModulesMixin {
  /**
   * A mixin for twisted.trial.unittest.SynchronousTestCase providing useful
   * methods for manipulating Python's module system.
   */

  replaceSysPath(sysPath) {
    /**
     * Replace sys.path, for the duration of the test, with the given value.
     */
    const originalSysPath = sys.path.slice();

    const cleanUpSysPath = () => {
      sys.path = originalSysPath.slice();
    };

    this.addCleanup(cleanUpSysPath);
    sys.path = sysPath.slice();
  }

  replaceSysModules(sysModules) {
    /**
     * Replace sys.modules, for the duration of the test, with the given value.
     */
    const originalSysModules = new Map(sys.modules);

    const cleanUpSysModules = () => {
      sys.modules.clear();
      for (const [name, mod] of originalSysModules) {
        sys.modules.set(name, mod);
      }
    };

    this.addCleanup(cleanUpSysModules);
    sys.modules.clear();
    for (const [name, mod] of sysModules) {
      sys.modules.set(name, mod);
    }
  }

  pathEntryWithOnePackage(pkgname = "test_package") {
    /**
     * Generate a FilePath with one package, named pkgname, on it, and
     * return the FilePath of the path entry.
     */
    const entry = new FilePath(this.mktemp());
    const pkg = entry.child("test_package");
    pkg.makedirs();
    pkg.child("__init__.py").setContent("");
    return entry;
  }
}

module.exports = { TwistedModulesMixin, FilePath, sys };
