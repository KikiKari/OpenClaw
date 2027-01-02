// abstraction-provenance: {"artifact_sha256": "d05888b61a7987703c6e97b976dab6df79eeafe8d8a3ea60dafa44c5fa74abb8", "source_sha256": "80f28d8fca4a09d87677882bde021820d9cf39a3b11a12405226211919cf13ce", "target_language": "javascript"}
// nodes.py — portiert nach javascript
// Quelle: python, Manager: nodes.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

class Node {
  constructor(tag, value, startMark, endMark) {
    this.tag = tag;
    this.value = value;
    this.startMark = startMark;
    this.endMark = endMark;
  }

  toString() {
    return `Node(tag=${this.tag}, value=${this.value})`;
  }
}

class ScalarNode extends Node {
  static id = 'scalar';

  constructor(tag, value, startMark = null, endMark = null, style = null) {
    super(tag, value, startMark, endMark);
    this.style = style;
  }
}

class CollectionNode extends Node {
  static id = 'collection';

  constructor(tag, value, startMark = null, endMark = null, flowStyle = null) {
    super(tag, value, startMark, endMark);
    this.flowStyle = flowStyle;
  }
}

class SequenceNode extends CollectionNode {
  static id = 'sequence';
}

class MappingNode extends CollectionNode {
  static id = 'mapping';
}
