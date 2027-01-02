// abstraction-provenance: {"artifact_sha256": "eae94a9a44708ed1c66e7a95fdf2def9927b6af684fb1966782f9220e1d33dba", "source_sha256": "37992bfb1083d00d333c529f3fd0c81a990aa69fb5038763bbf574c262c73606", "target_language": "javascript"}
// runtime_event.cpp — portiert nach javascript
// Quelle: cpp, Manager: runtime_event.cpp
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

'use strict';

const { EventEmitter } = require('events');

/**
 * @fileoverview Node-20-Port von runtime_event.cpp.
 *
 * Die C++-Implementierung hält eine FIFO-Queue und ruft alle Listener
 * synchron aus.  Node's `EventEmitter` liefert genau dieses Verhalten:
 * `emit` ruft die Listener synchron auf, und die Listener werden in der
 * Reihenfolge ihrer Registrierung ausgeführt.  Der Mutex entfällt, weil
 * Node-Events bereits thread-synchronisiert sind.
 */

class RuntimeEvent {
  /**
   * @param {string} type  Event-Typ.
   * @param {*} [payload]  Optionaler Payload.
   */
  constructor(type, payload) {
    this.type = type;
    this.payload = payload;
  }
}

/**
 * EventDispatcher, portiert aus runtime_event.cpp.
 *
 * `addListener` entspricht `on`, `enqueue` entspricht `emit` und
 * `dispatchAll` entspricht `emit`.  Die Prioritäts-Queue aus dem C++-
 * Quelltext wird bewusst nicht übernommen: Node-Events sind bereits
 * FIFO geordnet.
 */
class EventDispatcher extends EventEmitter {
  /** @type {Array<(...args: any[]) => void>} */
  #listeners = new Map();

  /** @type {Array<RuntimeEvent>} */
  #queue = [];

  /** @type {Map<string, Array<(...args: any[]) => void>>} */
  #listenerMap = new Map();

  addListener(ev, cb) {
    if (typeof cb !== 'function') {
      throw new TypeError('Listener muss eine Funktion sein');
    }
    if (!this.#listenerMap.has(ev.type)) {
      this.#listenerMap.set(ev.type, []);
    }
    this.#listenerMap.get(ev.type).push(cb);
  }

  enqueue(ev, priority) {
    // Die Priorität wird wie im C++-Quelltext ignoriert.
    this.#queue.push(ev);
  }

  dispatchAll() {
    while (this.#queue.length > 0) {
      const ev = this.#queue.shift();
      const listeners = this.#listenerMap.get(ev.type);
      if (listeners) {
        for (const fn of listeners) {
          fn(ev);
        }
      }
    }
  }
}

module.exports = { EventDispatcher, RuntimeEvent };
