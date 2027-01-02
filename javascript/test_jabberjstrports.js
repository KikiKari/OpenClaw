// abstraction-provenance: {"artifact_sha256": "cc36d4226b0a03f1443032f1f61e4950289203a45ef3a5e43f66936ecbb899b4", "source_sha256": "01fbb3c127b2805e2efca78dbcdd240893876fab19bd5bd405367f4cc8421921", "target_language": "javascript"}
// test_jabberjstrports.py — portiert nach javascript
// Quelle: python, Manager: test_jabberjstrports.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { TCPClient } = require('twisted/application/internet');
const { TestCase } = require('twisted/trial/unittest');
const { parse, client } = require('twisted/words/protocols/jabber/jstrports');

class JabberStrPortsPlaceHolderTests extends TestCase {
    'test_parse'() {
        const expected = ['TCP', ['DOMAIN', 65535, 'Factory'], {}];
        const got = parse('tcp:DOMAIN:65535', 'Factory');
        this.assertEqual(expected, got);
    }

    'test_client'() {
        const got = client('tcp:DOMAIN:65535', 'Factory');
        this.assertIsInstance(got, TCPClient);
    }
}

exports.JabberStrPortsPlaceHolderTests = JabberStrPortsPlaceHolderTests;
module.exports = JabberStrPortsPlaceHolderTests;
