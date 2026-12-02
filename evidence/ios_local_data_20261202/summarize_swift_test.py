#!/usr/bin/env python3
"""从 Mac swift test 日志汇总各测试套件用例数与总用例数。

用法：python evidence/ios_local_data_20261202/summarize_swift_test.py <log>
"""
from __future__ import annotations

import re
import sys
import pathlib


def main(path: pathlib.Path) -> int:
    text = path.read_text(encoding="utf-8", errors="replace")
    suites = {}
    for match in re.finditer(r"Test Suite '([^']+)' (passed|failed) at .*\n\s*Executed (\d+) tests, with (\d+) failures", text):
        suites[match.group(1)] = (int(match.group(3)), int(match.group(4)))
    for name in sorted(suites):
        count, failures = suites[name]
        print(f"{name}: {count} tests, {failures} failures")
    totals = re.findall(r"Executed (\d+) tests, with (\d+) failures", text)
    if totals:
        print("last:", totals[-1][0], "tests,", totals[-1][1], "failures")
    print("suite_count:", len(suites), "sum_tests:", sum(v[0] for v in suites.values()))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(pathlib.Path(sys.argv[1])))
