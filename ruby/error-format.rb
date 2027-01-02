# abstraction-provenance: {"artifact_sha256": "3cf566ea367e61e97175081b4697ad34362d3c4f5507456cbf93728c573741a1", "source_sha256": "1e778e500865ec8868f293682d0359358b7999650097c0c5da223bbfb32103c5", "target_language": "ruby"}
# error-format.mjs — portiert nach ruby
# Quelle: javascript, Manager: error-format.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

def format_error_message(error)
  if error.is_a?(Error)
    error.message || error.name || "Error"
  else
    error.to_s
  end
end
