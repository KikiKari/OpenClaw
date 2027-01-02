// abstraction-provenance: {"artifact_sha256": "4a6146abdb98a96baee702fea257dd160eaa61e1249e0fd9ec31fc7731cac1b8", "source_sha256": "bb9df3ecf0a11cdabc75616b16f9a05e311e4ddfc61c41a409b2e0b09009b436", "target_language": "javascript"}
// websocket.py — portiert nach javascript
// Quelle: python, Manager: websocket.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const WebSocket = require('ws');
const { EventEmitter } = require('events');

/**
 * Re-exported from the internal implementation module.
 * In a real Node.js environment, these would be defined in a separate file or
 * imported from a package like 'twisted-websocket' if it were ported as a library.
 * Here we define minimal stubs to match the original Python module's exports
 * for demonstration purposes, assuming the core logic is handled by the 'ws' library.
 */

class ConnectionRejected extends Error {
    constructor(message) {
        super(message);
        this.name = 'ConnectionRejected';
    }
}

class WebSocketClientEndpoint {
    static new(url) {
        return new WebSocketClientEndpointImpl(url);
    }

    connect() {
        // In the original Python code, this creates a factory and connects.
        // Here we directly create a client connection using 'ws'.
        const ws = new WebSocket(this.url);
        return new Promise((resolve, reject) => {
            ws.on('open', () => resolve(ws));
            ws.on('error', (err) => reject(err));
            ws.on('close', () => reject(new Error('Connection closed unexpectedly')));
        });
    }

    constructor(url) {
        this.url = url;
    }
}

class WebSocketClientFactory {
    constructor(protocolOptions) {
        this.protocolOptions = protocolOptions || {};
    }

    createProtocol() {
        return new WebSocketProtocolImpl(this.protocolOptions);
    }
}

class WebSocketResource {
    // In Twisted, this is a resource handler. In Node.js, we typically handle
    // routes directly or use an Express/Fastify middleware. This class serves
    // as a conceptual placeholder for the server-side resource logic.
    handleRequest(req, res) {
        // Implementation depends on the specific routing layer (e.g., Express).
        // For now, we assume this is handled by the application framework.
        return new Promise((resolve) => resolve());
    }
}

class WebSocketServerFactory {
    constructor(protocolOptions) {
        this.protocolOptions = protocolOptions || {};
    }

    createProtocol() {
        return new WebSocketProtocolImpl(this.protocolOptions);
    }
}

class WebSocketTransport {
    // Represents the underlying transport layer abstraction.
    // In Node.js, the 'ws' library handles the low-level details.
    constructor(wsInstance) {
        this.ws = wsInstance;
    }

    send(data) {
        if (this.ws.readyState === WebSocket.OPEN) {
            this.ws.send(data);
            return true;
        }
        return false;
    }

    close(code, reason) {
        if (this.ws.readyState === WebSocket.OPEN) {
            this.ws.close(code, reason);
        }
    }
}

class WebSocketProtocolImpl extends EventEmitter {
    constructor(options = {}) {
        super();
        this.binaryType = options.binaryType || 'arraybuffer'; // Default to arraybuffer for compatibility
        this._ws = null;
        this._transport = null;
        this._connected = false;
    }

    connect(wsInstance) {
        this._ws = wsInstance;
        this._setupEventListeners();
        return new WebSocketTransport(wsInstance);
    }

    _setupEventListeners() {
        const self = this;
        this._ws.on('message', (data) => {
            self.emit('message', data);
        });

        this._ws.on('open', () => {
            self._connected = true;
            self.emit('open');
        });

        this._ws.on('close', (code, reason) => {
            self._connected = false;
            self.emit('close', code, reason);
        });

        this._ws.on('error', (err) => {
            self.emit('error', err);
        });
    }

    send(data) {
        if (this._ws && this._ws.readyState === WebSocket.OPEN) {
            return this._ws.send(data);
        }
        throw new Error('WebSocket is not open');
    }

    close(code, reason) {
        if (this._ws) {
            return this._ws.close(code, reason);
        }
    }

    get connected() {
        return this._connected;
    }
}

// Re-export list to match Python __all__
module.exports = {
    ConnectionRejected,
    WebSocketClientEndpoint,
    WebSocketClientFactory,
    WebSocketProtocol: WebSocketProtocolImpl, // Exposing the class for users to extend or use directly
    WebSocketResource,
    WebSocketServerFactory,
    WebSocketTransport,
};
