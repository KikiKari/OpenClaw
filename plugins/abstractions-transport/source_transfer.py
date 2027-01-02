"""Receive one bounded source over SSH. No archive paths or remote shell arguments."""
import gzip
import hashlib
import io
import os
from pathlib import Path
import re
import sys
import uuid
import zlib


def location(attempt, digest):
    if str(uuid.UUID(attempt)) != attempt or not re.fullmatch("[0-9a-f]{64}", digest):
        raise ValueError("invalid transfer identity")
    root = Path.home() / ".openclaw" / "abstractions-inbox"
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    if root.is_symlink() or (os.name == "posix" and
            (root.stat().st_uid != os.getuid() or root.stat().st_mode & 0o077)):
        raise ValueError("unsafe transfer directory")
    return root / (attempt + "-" + digest + ".gz")


def unpack(data, digest):
    if len(data) > 101_000_000:
        raise ValueError("oversized compressed source")
    with gzip.GzipFile(fileobj=io.BytesIO(data)) as stream:
        raw = stream.read(100_000_001)
    if len(raw) > 100_000_000 or hashlib.sha256(raw).hexdigest() != digest:
        raise ValueError("invalid source")
    return raw


def receive(stream, node):
    target, attempt, digest = stream.readline(160).decode("ascii").split()
    if target != node:
        raise ValueError("wrong node")
    dest = location(attempt, digest)
    data = stream.read(101_000_001)
    unpack(data, digest)
    with dest.open("xb") as out:
        try:
            out.write(data)
            out.flush()
        except OSError:
            out.close()
            dest.unlink()
            raise
    return digest


def restore(job, node):
    if "source_transfer" not in job:
        return
    if job.pop("source_transfer") != "ssh-gzip-v1" or job["selected_node"] != node:
        raise ValueError("invalid transfer")
    dest = location(job["attempt_id"], job["source_sha256"])
    if dest.is_symlink() or not dest.is_file():
        raise ValueError("invalid transfer path")
    try:
        with dest.open("rb") as stream:
            raw = unpack(stream.read(101_000_001), job["source_sha256"])
        if "source_contract_version" in job:
            if (job["source_contract_version"] != 2 or job.get("correction_rule") != "strip_utf8_bom_v1"
                    or job["source_language"] != "python" or not raw.startswith(b"\xef\xbb\xbf")
                    or hashlib.sha256(raw[3:]).hexdigest() != job["payload_sha256"]):
                raise ValueError("invalid correction")
            raw = raw[3:]
        job["source_text"] = raw.decode("utf-8")
    except (EOFError, zlib.error) as error:
        raise ValueError("invalid compressed source") from error
    finally:
        dest.unlink()


if __name__ == "__main__":
    if len(sys.argv) != 2 or not re.fullmatch("node[1-6]", sys.argv[1]):
        raise SystemExit("expected node id")
    print(receive(sys.stdin.buffer, sys.argv[1]))
