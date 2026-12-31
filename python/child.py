#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "bd351d4d56a595c96437c130613d15d58afc08bfdd0ad3a2ffc143cc22832772", "source_sha256": "b8fa852757ea26959778992a4985b2fc0a35da72b550692b444ccd669260f014", "target_language": "python"}
# child.js — portiert nach python
# Quelle: javascript, Manager: child.js
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

import os
import signal
import sys
import time

print("ready", flush=True)

keep_alive = time.setinterval(lambda: None, 1000) if hasattr(time, "setinterval") else None

def shutdown():
    if keep_alive is not None:
        time.clearinterval(keep_alive)
    sys.exit(0)

signal.signal(signal.SIGTERM, shutdown)
signal.signal(signal.SIGINT, shutdown)
