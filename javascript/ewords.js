// abstraction-provenance: {"artifact_sha256": "74db8f6d4ff42e025020f66de6482f7ce24291ff312215bdfc7c24cb7181bb9d", "source_sha256": "299e14ad0295e9c8d0b950a35d94b4d2976397a32db7e1a621a9165acb6433c6", "target_language": "javascript"}
// ewords.py — portiert nach javascript
// Quelle: python, Manager: ewords.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

module.exports = {
  WordsError: class WordsError extends Error {
    constructor(...args) {
      super(...args);
    }

    toString() {
      return `${this.constructor.name}: ${super.toString()}`;
    }
  },
  NoSuchUser: class NoSuchUser extends WordsError {},
  DuplicateUser: class DuplicateUser extends WordsError {},
  NoSuchGroup: class NoSuchGroup extends WordsError {},
  DuplicateGroup: class DuplicateGroup extends WordsError {},
  AlreadyLoggedIn: class AlreadyLoggedIn extends WordsError {},
  __all__: ["WordsError", "NoSuchUser", "DuplicateUser", "NoSuchGroup", "DuplicateGroup", "AlreadyLoggedIn"],
};
