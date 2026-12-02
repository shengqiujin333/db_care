#!/usr/bin/env python3
"""Read-only consistency check for file_manifest.txt after the real-device BLE verification."""
import collections
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = os.path.join(ROOT, "file_manifest.txt")
VERIFY_DIRS = ("ios", "scripts/ios", "evidence/ios_ble_device_verify_20261202")


def main():
    with open(MANIFEST, encoding="utf-8") as fh:
        entries = [line.split("|", 1)[0].strip().replace("\\", "/")
                   for line in fh
                   if line.strip() and not line.lstrip().startswith("#")]
    entry_set = set(entries)
    missing = [p for p in entries if not os.path.exists(os.path.join(ROOT, p))]
    dups = [p for p, n in collections.Counter(entries).items() if n > 1]
    unlisted = []
    for sub in VERIFY_DIRS:
        base = os.path.join(ROOT, sub)
        for cur, _dirs, files in os.walk(base):
            for f in files:
                rel = os.path.relpath(os.path.join(cur, f), ROOT).replace("\\", "/")
                if rel not in entry_set:
                    unlisted.append(rel)

    print("manifest entries:", len(entries))
    print("missing on disk:", len(missing))
    for p in missing[:40]:
        print("  MISSING", p)
    print("duplicate entries:", len(dups))
    for p in dups[:40]:
        print("  DUP", p)
    print("unlisted files in verified dirs:", len(unlisted))
    for p in sorted(unlisted)[:60]:
        print("  UNLISTED", p)
    ok = not missing and not dups and not unlisted
    print("RESULT:", "CONSISTENT" if ok else "INCONSISTENT")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
