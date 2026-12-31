#!/usr/bin/env python3
"""Verify bundled iOS binary watchface & icon assets against bundled-assets.sha256."""
import hashlib
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def main() -> int:
    checksum_file = ROOT / "bundled-assets.sha256"
    if not checksum_file.is_file():
        print("::error::Missing ios/bundled-assets.sha256", file=sys.stderr)
        return 1

    checked = 0
    for line in checksum_file.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line:
            continue
        expected, rel = line.split(None, 1)
        rel = rel.strip().lstrip("*")
        target = ROOT / rel
        if not target.is_file():
            print(f"::error::Missing bundled asset: {rel}", file=sys.stderr)
            return 1
        actual = hashlib.sha256(target.read_bytes()).hexdigest()
        if actual != expected:
            print(f"::error::SHA-256 mismatch for {rel}: got {actual}, expected {expected}", file=sys.stderr)
            return 1
        print(f"sha256 ok {rel} ({target.stat().st_size} bytes)")
        checked += 1

    if checked == 0:
        print("::error::No entries in bundled-assets.sha256", file=sys.stderr)
        return 1
    print(f"Verified {checked} bundled iOS assets.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
