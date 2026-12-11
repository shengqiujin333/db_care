#!/usr/bin/env python3
"""file_manifest.txt 机械核对：格式（path | status | purpose）与路径存在性。

用法：python evidence/ios_local_data_20261202/check_manifest_lines.py <repo-root>
退出码：0 无格式错误且本次新增条目均存在；1 有失败项。
只报告，不修改任何文件。
"""
from __future__ import annotations

import pathlib
import sys

NEW_PREFIXES = ("ios/", "evidence/ios_local_data_20261202/", "artifacts/ios_implementation.md")


def main(root: pathlib.Path) -> int:
    lines = (root / "file_manifest.txt").read_text(encoding="utf-8").splitlines()
    bad = []
    missing = []
    for index, line in enumerate(lines, 1):
        if not line.strip() or line.startswith("#"):
            continue
        parts = line.split("|")
        if len(parts) < 3:
            bad.append((index, line[:100]))
            continue
        path = parts[0].strip()
        status = parts[1].strip()
        if status not in {"active", "coarse", "history", "deleted", "renamed"}:
            bad.append((index, "status=" + status))
        if path and not (root / path).exists():
            missing.append((index, path))

    new_missing = [item for item in missing if any(item[1].startswith(p) for p in NEW_PREFIXES)]
    print(f"lines={len(lines)} format_bad={len(bad)} missing_total={len(missing)}")
    for item in bad[:10]:
        print("FORMAT", item)
    for item in new_missing:
        print("MISSING(new)", item)
    failed = bool(bad) or bool(new_missing)
    print("RESULT", "FAIL" if failed else "PASS")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main(pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()))
