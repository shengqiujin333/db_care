"""A-3 交付前清单回读：确认新增的清单条目在真实工作区存在、且格式为 path | status | purpose。

只读 file_manifest.txt 与本地文件系统，不修改任何文件。
"""
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
MANIFEST = REPO / "file_manifest.txt"
PREFIX = "evidence/android_alarm_diagnostics_a3_20261202"
ARTIFACT = "artifacts/android_implementation_alarm_diagnostics_a3.md"


def main():
    rows = []
    bad_format = []
    for i, line in enumerate(MANIFEST.read_text(encoding="utf-8").splitlines(), 1):
        s = line.strip()
        if not s:
            continue
        if s.startswith(PREFIX) or s.startswith(ARTIFACT):
            parts = [p.strip() for p in s.split("|")]
            if len(parts) != 3 or not parts[2]:
                bad_format.append((i, s))
                continue
            rows.append((i, parts[0], parts[1]))
    missing = [r for r in rows if not (REPO / r[1].rstrip("/")).exists()]
    print("matched entries: %d" % len(rows))
    for i, p, st in rows:
        print("  line %-5d %-8s %s" % (i, st, p))
    print("bad format entries: %s" % (bad_format or "none"))
    print("missing on disk: %s" % ([(i, p) for i, p, _ in missing] or "none"))
    return 0 if not bad_format and not missing else 1


if __name__ == "__main__":
    sys.exit(main())
