// abstraction-provenance: {"artifact_sha256": "b1e5fcdde3d6cff1dafca78d00f9c285a891c617e134131afb5d0a60df51e774", "source_sha256": "1548a7507919179645e01b8a4d78dc8cd0d4acfe9e0e8be6dfd065f67527de29", "target_language": "javascript"}
// jstrports.py — portiert nach javascript
// Quelle: python, Manager: jstrports.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const _parseTCPSSL = (factory, domain, port) => {
  return [domain.toUpperCase(), parseInt(port, 10), factory], {};
};

const _parseUNIX = (factory, address) => {
  return [address, factory], {};
};

const _funcs = {
  tcp: _parseTCPSSL,
  unix: _parseUNIX,
  ssl: _parseTCPSSL,
};

const parse = (description, factory) => {
  const [args, kw] = _parse(description);
  return [args[0].toUpperCase(), ..._funcs[args[0]](factory, ...args.slice(1), ...kw)];
};

const client = (description, factory) => {
  const [name, args, kw] = parse(description, factory);
  return internet[name + "Client"](...args, ...kw);
};
