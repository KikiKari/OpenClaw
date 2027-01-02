// abstraction-provenance: {"artifact_sha256": "238389cf43021292a66716f700328175518c2ab106a27d60c6bc1900814dbfc8", "source_sha256": "504b3d88b83d962b1ab540c47fefe4800385b1f6fea69ace5a1a518049686a01", "target_language": "javascript"}
// rewrite.py — portiert nach javascript
// Quelle: python, Manager: rewrite.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"use strict";

const Resource = require("node:resource");

class RewriterResource extends Resource {
  constructor(orig, ...rewriteRules) {
    super();
    this.resource = orig;
    this.rewriteRules = [...rewriteRules];
  }

  _rewrite(request) {
    for (const rewriteRule of this.rewriteRules) {
      rewriteRule(request);
    }
  }

  getChild(path, request) {
    request.postpath.unshift(path);
    request.prepath.pop();
    this._rewrite(request);
    path = request.postpath.shift();
    request.prepath.push(path);
    return this.resource.getChildWithDefault(path, request);
  }

  render(request) {
    this._rewrite(request);
    return this.resource.render(request);
  }
}

function tildeToUsers(request) {
  if (request.postpath.length > 0 && request.postpath[0][0] === "~") {
    request.postpath[0] = ["users", request.postpath[0].slice(1)];
    request.path = "/" + request.prepath.concat(request.postpath).join("/");
  }
}

function alias(aliasPath, sourcePath) {
  const sourcePathParts = sourcePath.split("/");
  const aliasPathParts = aliasPath.split("/");

  return function rewriter(request) {
    if (request.postpath.slice(0, aliasPathParts.length).join("/") === aliasPathParts.join("/")) {
      const after = request.postpath.slice(aliasPathParts.length);
      request.postpath = sourcePathParts.concat(after);
      request.path = "/" + request.prepath.concat(request.postpath).join("/");
    }
  };
}

module.exports = { RewriterResource, tildeToUsers, alias };
