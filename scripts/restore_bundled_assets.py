#!/usr/bin/env python3
import base64, hashlib, pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent
def main():
    restored=[]
    for b in sorted(ROOT.rglob("*.b64")):
        if ".git" in b.parts: continue
        out=b.with_name(b.name[:-4]); data=base64.b64decode(b.read_text()); out.write_bytes(data); restored.append(out)
        print(f"restored {out.relative_to(ROOT)} ({len(data)} bytes)")
    print(f"{len(restored)} assets restored"); return 0
if __name__=="__main__": raise SystemExit(main())
