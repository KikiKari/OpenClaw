// abstraction-provenance: {"artifact_sha256": "07eb1fd60ea9454d08fdb5d3e22936176b26b4a32fc47a739d48fbb3457dd505", "source_sha256": "c8015fcbac23c2edfd882e13a3cb1c4f63d91713d74eb2f2eee7a3bc8e8efeb3", "target_language": "javascript"}
// __init__.py — portiert nach javascript
// Quelle: python, Manager: __init__.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { deprecatedModuleAttribute } = require("twisted/python/deprecate");
const { Version } = require("twisted/python/versions");
const protoHelpers = require("twisted/test/proto_helpers");

for (const obj of protoHelpers.__all__) {
    deprecatedModuleAttribute(
        new Version("Twisted", 19, 7, 0),
        `Please use twisted.internet.testing.${obj} instead.`,
        "twisted.test.proto_helpers",
        obj,
    );
}
