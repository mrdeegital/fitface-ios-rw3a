#!/usr/bin/env python3
"""Restore bundled binary assets stored as .b64 text in this repository.

The repository keeps binary assets (watch-face .bin and PNGs) as base64 text
so the whole source tree can be pushed as UTF-8. CI and the local macOS build
script run this first; it is a no-op for assets already present as binaries.
"""
import base64
import hashlib
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

def main() -> int:
    restored = []
    for b64_path in sorted(ROOT.rglob("*.b64")):
        if ".git" in b64_path.parts:
            continue
        out = b64_path.with_name(b64_path.name[:-4])
        data = base64.b64decode(b64_path.read_text())
        out.write_bytes(data)
        restored.append(out.relative_to(ROOT).as_posix())
        print(f"restored {out.relative_to(ROOT)} ({len(data)} bytes)")
    checksum_file = ROOT / "bundled-assets.sha256"
    if checksum_file.exists() and restored:
        for line in checksum_file.read_text().splitlines():
            if not line.strip():
                continue
            expected, rel = line.split(None, 1)
            rel = rel.strip().lstrip("*")
            actual = hashlib.sha256((ROOT / rel).read_bytes()).hexdigest()
            if actual != expected:
                print(f"::error::SHA-256 mismatch for {rel}", file=sys.stderr)
                return 1
            print(f"sha256 ok {rel}")
    if not restored:
        print("no .b64 assets found; nothing to restore")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
