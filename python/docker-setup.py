#!/usr/bin/env python3
# abstraction-provenance: {"artifact_sha256": "b7d22a91306b5847374e8a642e3257e5f37d668d8f25937c6a616e1db7ce7fb4", "source_sha256": "95615daf15acdd0cdb8f7ee4c511a1482058ef3793d285e75dace6c512c7b768", "target_language": "python"}
# docker-setup.sh — portiert nach python
# Quelle: shell, Manager: docker-setup.sh
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

"""
Entrypoint script for Docker setup.
Delegates execution to the actual setup script located in scripts/docker/setup.sh.
"""

import os
import sys
from pathlib import Path

def main() -> int:
    """
    Main entry point.
    
    Resolves the root directory of this script and attempts to execute
    the Docker setup script found at 'scripts/docker/setup.sh' relative to it.
    If the setup script is not found, prints an error message to stderr and exits with code 1.
    Otherwise, delegates all arguments to the setup script using os.execv.
    
    Returns:
        Exit code of the setup script (0 for success).
    """
    # Get the directory containing this script file
    root_dir = Path(__file__).resolve().parent
    
    # Construct the path to the setup script
    script_path = root_dir / "scripts" / "docker" / "setup.sh"
    
    if not script_path.exists():
        print(f"Docker setup script not found at {script_path}", file=sys.stderr)
        return 1
    
    # Execute the setup script with all provided arguments
    # os.execv replaces the current process image, so this function never returns
    # unless an exception occurs before execv is called.
    try:
        os.execv(str(script_path), [str(script_path)] + sys.argv[1:])
    except FileNotFoundError as e:
        print(f"Error executing setup script: {e}", file=sys.stderr)
        return 1

if __name__ == "__main__":
    sys.exit(main())
