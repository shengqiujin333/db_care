#!/usr/bin/env python3
"""核查 D2 修复标记仍在最终 APK 中，且旧时间节流符号已消失（只读）。"""
import zipfile

MARKERS = [
    b"lastAlarmTime",
    b"alarm_episode_",
    b"AlarmEpisodeStore",
    b"EPISODE_ALREADY_ALARMED",
    b"FLOOR_NOT_ELAPSED",
]

APKS = (
    "dengbei_care/app/build/outputs/apk/debug/app-debug.apk",
    "dengbei_care/app/build/outputs/apk/atest/app-atest.apk",
)

lines = []
for path in APKS:
    lines.append(f"== {path}")
    with zipfile.ZipFile(path) as z:
        blobs = {n: z.read(n) for n in z.namelist() if n.endswith(".dex")}
    for marker in MARKERS:
        lines.append(f"   {marker.decode():26s} count={sum(b.count(marker) for b in blobs.values())}")
out = "\n".join(lines)
open("evidence/android_alarm_episode_a4_20261202/26_dex_d2_markers.txt", "w", encoding="utf-8").write(out + "\n")
print(out)
