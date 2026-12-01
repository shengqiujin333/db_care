#!/usr/bin/env python3
"""核查 release 合并清单中是否存在 atest 测试入口（只读）。"""
import re

path = "evidence/android_alarm_episode_a4_20261202/28a_manifest_release.txt"
text = open(path, encoding="utf-8", errors="replace").read()
receivers = len(re.findall(r"E: receiver", text))
markers = len(re.findall(r"(?i)atest|TestFeed", text))
out = [
    "== A-FINAL(release) app-release.apk AndroidManifest",
    f"   E: receiver count = {receivers}",
    f"   atest/TestFeed marker count = {markers}",
    "   结论：" + ("release 清单不含测试入口" if markers == 0 else "发现测试入口，需排查"),
]
body = "\n".join(out)
open("evidence/android_alarm_episode_a4_20261202/28b_release_manifest_check.txt", "w", encoding="utf-8").write(body + "\n")
print(body)
