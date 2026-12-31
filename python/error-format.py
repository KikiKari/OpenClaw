# abstraction-provenance: {"artifact_sha256": "c54f2869bcc6809467876350c5299b4f39d926b3d50264d4a61bdc7257a0e3da", "source_sha256": "1e778e500865ec8868f293682d0359358b7999650097c0c5da223bbfb32103c5", "target_language": "python"}
# error-format.mjs — portiert nach python
# Quelle: javascript, Manager: error-format.mjs
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

def format_error_message(error):
    if isinstance(error, Exception):
        return error.args[0] if error.args else error.name or "Error"
    return str(error)
