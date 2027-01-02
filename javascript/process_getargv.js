// abstraction-provenance: {"artifact_sha256": "fa69b99d856477f838ce8c3c86c8055c312c4200aca8b0beacf426eb5840d00b", "source_sha256": "8391eab3801127c73b49d91c613f8f0f1810aef6ea717f7839adf0cdeff2a2e4", "target_language": "javascript"}
// process_getargv.py — portiert nach javascript
// Quelle: python, Manager: process_getargv.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { argv, stdout } = process;

if (import.meta.main) {
  stdout.write(argv.join("\0"));
  stdout.flush();
}
