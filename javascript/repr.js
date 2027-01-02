// abstraction-provenance: {"artifact_sha256": "db20ca26d3044815465b9513fbf08cef366ca548cba055035c2b58221be73b69", "source_sha256": "97fb41e4f461c0efda9ea4825e18a4294f19dd5cec149aa41a8371d9c2da3aaa", "target_language": "javascript"}
// repr.py — portiert nach javascript
// Quelle: python, Manager: repr.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { print } = require('rich');

class Bird {
  constructor(name, eats = null, fly = true, extinct = false) {
    this.name = name;
    this.eats = eats ? [...eats] : [];
    this.fly = fly;
    this.extinct = extinct;
  }
}

// Note that the repr is still generated without Rich
// Try commenting out the following line
print(BIRDS);
