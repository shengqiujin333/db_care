#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Scan the APK pulled from the device (/data/app/.../base.apk) for A-FINAL exclusion."""
import re
import subprocess
import zipfile

APK = r"D:/mypro/beiwo2/AIP/evidence/android_controlled_reading_input_verify_20261202/53_device_base_afinal.apk"
AAPT = r"D:/mylearn/android_jdk/build-tools/34.0.0/aapt.exe"
APKSIGNER = r"D:/mylearn/android_jdk/build-tools/34.0.0/apksigner.bat"

def run(cmd):
    p = subprocess.run(cmd, capture_output=True)
    return p.returncode, p.stdout.decode("utf-8", "replace") + p.stderr.decode("utf-8", "replace")

lines = []
rc, badging = run([AAPT, "dump", "badging", APK])
lines.append("== badging ==")
for ln in badging.splitlines():
    if re.match(r"^(package:|sdkVersion|targetSdkVersion|application-label:)", ln):
        lines.append(ln)
rc, tree = run([AAPT, "dump", "xmltree", APK, "AndroidManifest.xml"])
recv_names = []
cur = None
for ln in tree.splitlines():
    s = ln.strip()
    if s.startswith("E: receiver"):
        cur = []
        recv_names.append(cur)
    elif cur is not None:
        m = re.search(r'android:name\(0x[0-9a-f]+\)="([^"]+)"', s)
        if m:
            cur.append(m.group(1))
        elif s.startswith("E: "):
            cur = None
lines.append("== receivers ==")
for r in recv_names:
    lines.append("  " + (r[0] if r else "?"))
lines.append("atest receiver present: " + str(any("atest" in (r[0] if r else "") for r in recv_names)))
lines.append("manifest atest string hits: " + str(len(re.findall(r"atest", tree))))
rc, cert = run([APKSIGNER, "verify", "--print-certs", APK])
lines.append("== signature ==")
lines.append("apksigner_rc=%d %s" % (rc, "; ".join(re.findall(r"Signer #1 certificate SHA-256 digest: ([0-9a-f]+)", cert))))
lines.append("== dex markers ==")
markers = ["com/jinyuni/dengbei_care/atest", "com.jinyuni.dengbei_care.atest", "TestFeedReceiver",
           "AtestFeedCommand", "com.jinyuni.dengbei_care.atest.ENABLE",
           "com.jinyuni.dengbei_care.atest.FEED", "ATEST_ENABLE", "ATEST_FEED", "ATEST_INGEST"]
with zipfile.ZipFile(APK) as z:
    dexes = sorted(n for n in z.namelist() if re.match(r"classes\d*\.dex$", n))
    blob = b"".join(z.read(n) for n in dexes)
lines.append("dex_files=%s total_bytes=%d" % (dexes, len(blob)))
for m in markers:
    lines.append("  %s: %d" % (m, blob.count(m.encode())))
print("\n".join(lines))
open(r"D:/mypro/beiwo2/AIP/evidence/android_controlled_reading_input_verify_20261202/54_device_afinal_apk_scan.txt", "w", encoding="utf-8").write("\n".join(lines) + "\n")
