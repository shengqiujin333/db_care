#!/usr/bin/env python3
"""A-4 / A-TEST 与 A-FINAL 的字节级隔离核查（只读，不修改 APK）。

用法：python scan_apk_markers.py <apk> [<apk> ...]
输出：每个 APK 的 dex 中是否出现测试入口符号，以及清单组件清单。
"""
import sys
import zipfile

MARKERS = [
    b"com/jinyuni/dengbei_care/atest",
    b"TestFeedReceiver",
    b"AtestFeedCommand",
    b"ATEST_INGEST",
    b"atest.ENABLE",
    b"atest.FEED",
    b"AlarmEpisodeTracker",  # 生产模块，两种包都应有（对照）
]


def scan(path):
    print(f"== {path}")
    with zipfile.ZipFile(path) as z:
        dex_names = [n for n in z.namelist() if n.endswith(".dex")]
        blobs = {n: z.read(n) for n in dex_names}
        for marker in MARKERS:
            hits = {n: blob.count(marker) for n, blob in blobs.items() if marker in blob}
            print(f"   {marker.decode():45s} count={sum(hits.values())} in={sorted(hits)}")


if __name__ == "__main__":
    for p in sys.argv[1:]:
        scan(p)
