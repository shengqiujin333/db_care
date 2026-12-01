#!/usr/bin/env python3
"""对比 A-FINAL / A-TEST 的 badging：包身份、权限集合、launchable activity（只读）。"""
import re

path = "21_apk_badging.txt"
txt = open(path, encoding="utf-8", errors="replace").read()
fin, ate = txt.split("=== A-TEST app-atest.apk ===")


def perms(s):
    return set(re.findall(r"uses-permission: name='([^']+)'", s))


pf, pt = perms(fin), perms(ate)
lines = []
lines.append(f"A-FINAL permissions: {len(pf)}")
lines.append(f"A-TEST permissions: {len(pt)}")
lines.append(f"only in FINAL: {sorted(pf - pt)}")
lines.append(f"only in ATEST: {sorted(pt - pf)}")
for label, text in (("FINAL", fin), ("ATEST", ate)):
    m = re.search(r"package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", text)
    lines.append(f"{label} package: {m.groups() if m else None}")
    lines.append(f"{label} launchable: {re.findall(chr(34) + 'launchable-activity: name=' + chr(39) + '([^' + chr(39) + ']+)' + chr(39), text)}")
out = "\n".join(lines)
open("24_identity_and_permission_diff.txt", "w", encoding="utf-8").write(out + "\n")
print(out)
