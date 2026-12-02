#!/usr/bin/env python3
"""Read-only consistency check for the shared file_manifest.txt after this verification."""
import collections
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = os.path.join(ROOT, "file_manifest.txt")


def main():
    with open(MANIFEST, encoding="utf-8") as fh:
        entries = [line.split("|", 1)[0].strip().replace("\\", "/")
                   for line in fh
                   if line.strip() and not line.lstrip().startswith("#")]
    missing = [p for p in entries if not os.path.exists(os.path.join(ROOT, p))]
    dups = [p for p, n in collections.Counter(entries).items() if n > 1]
    evidence_dir = os.path.join(ROOT, "evidence", "ios_verify_20261202")
    on_disk = set()
    for cur, _dirs, files in os.walk(evidence_dir):
        for f in files:
            on_disk.add(os.path.relpath(os.path.join(cur, f), ROOT).replace("\\", "/"))
    unlisted = sorted(on_disk - set(entries))
    print("manifest entries:", len(entries))
    print("missing on disk:", len(missing))
    for p in missing[:30]:
        print("  MISSING", p)
    print("duplicate entries:", len(dups))
    for p in dups[:30]:
        print("  DUP", p)
    print("unlisted files under evidence/ios_verify_20261202:", len(unlisted))
    for p in unlisted:
        print("  UNLISTED", p)
    ok = not missing and not dups and not unlisted
    print("RESULT:", "CONSISTENT" if ok else "INCONSISTENT")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
