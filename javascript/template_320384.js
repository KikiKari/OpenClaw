// abstraction-provenance: {"artifact_sha256": "12d3414d2420c23d72a3c12c855a2be8afb162a5a0f216b2caee231b1e62dbf0", "source_sha256": "32038495c2e5e99418125aae59f5d160f980f6d851a4983adb535ad219fb6dba", "target_language": "javascript"}
// template.py — portiert nach javascript
// Quelle: python, Manager: template.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { CharRef } = require('./_stan');
const {
    CDATA,
    TEMPLATE_NAMESPACE,
    VALID_HTML_TAG_NAMES,
    Comment,
    Element,
    Flattenable,
    Tag,
    TagLoader,
    XMLFile,
    XMLString,
    flatten,
    flattenString,
    renderElement,
    renderer,
    slot,
    tags,
} = require('./_template_util');

module.exports = {
    TEMPLATE_NAMESPACE,
    VALID_HTML_TAG_NAMES,
    Element,
    Flattenable,
    TagLoader,
    XMLString,
    XMLFile,
    renderer,
    flatten,
    flattenString,
    tags,
    Comment,
    CDATA,
    Tag,
    slot,
    CharRef,
    renderElement,
};
