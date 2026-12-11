#!/usr/bin/env python3
"""Read-only consistency check for file_manifest.txt after the report verification."""
import collections
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = os.path.join(ROOT, "file_manifest.txt")
VERIFY_DIRS = ("evidence/ios_report_verify_20261212",)


def main():
    entries = []
    active = []
    with open(MANIFEST, encoding="utf-8") as fh:
        for line in fh:
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            parts = line.split("|")
            if len(parts) < 2:
                continue
            path = parts[0].strip().replace("\\", "/")
            status = parts[1].strip()
            entries.append(path)
            if status == "active":
                active.append(path)
    entry_set = set(entries)
    missing = [p for p in active if not os.path.exists(os.path.join(ROOT, p))]
    dups = [p for p, n in collections.Counter(entries).items() if n > 1]
    unlisted = []
    for sub in VERIFY_DIRS:
        base = os.path.join(ROOT, sub)
        for cur, _dirs, files in os.walk(base):
            for f in files:
                rel = os.path.relpath(os.path.join(cur, f), ROOT).replace("\\", "/")
                if rel not in entry_set:
                    unlisted.append(rel)

    print("manifest entries:", len(entries), "active:", len(active))
    print("missing active paths:", len(missing))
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
