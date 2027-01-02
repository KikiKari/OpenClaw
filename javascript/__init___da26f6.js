// abstraction-provenance: {"artifact_sha256": "ff537414a750ad8ae48b1c249302a069554fe61c4f0d289d2f3881e110ef406d", "source_sha256": "da26f6b32f9a9970fc8abb0ba251458e378dbabf019da5f005668e0804a6b055", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, Manager: __init__.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

module.exports = {
  name: "twisted.trial",
  version: "24.3.0",
  description: "Twisted Trial: Asynchronous unit testing framework.",
  license: "Apache-2.0",
  author: "Jonathan Lange",
  maintainers: ["Jonathan Lange"],
  homepage: "https://twistedmatrix.com/",
  repository: {
    type: "git",
    url: "https://github.com/twisted/twisted.git",
  },
  keywords: ["testing", "unittest", "trial", "async"],
  engines: { node: ">=20" },
  scripts: {
    test: "node test.js",
  },
  files: [
    "README.md",
    "LICENSE",
    "package.json",
    "index.js",
    "trial.js",
    "runner.js",
    "unittest.js",
    "testresult.js",
    "testloader.js",
    "testrunner.js",
    "testcase.js",
    "testsuite.js",
    "testloader.js",
    "runner.js",
    "unittest.js",
    "trial.js",
    "index.js",
  ],
};
