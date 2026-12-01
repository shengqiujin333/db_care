#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Independent host-side evidence for APP-CI A-TEST controlled reading input.

Outputs numbered evidence files into this directory. Read-only with respect to
the product source tree; only writes evidence files here.
"""
import hashlib
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile

EV = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(EV, "..", ".."))
APP = os.path.join(REPO, "dengbei_care")
BUILD_TOOLS = r"D:/mylearn/android_jdk/build-tools/34.0.0"
AAPT = os.path.join(BUILD_TOOLS, "aapt.exe")
APKSIGNER = os.path.join(BUILD_TOOLS, "apksigner.bat")
APKS = {
    "debug": os.path.join(APP, "app/build/outputs/apk/debug/app-debug.apk"),
    "release": os.path.join(APP, "app/build/outputs/apk/release/app-release.apk"),
    "atest": os.path.join(APP, "app/build/outputs/apk/atest/app-atest.apk"),
}
OUT = lambda name: os.path.join(EV, name)


def run(cmd):
    p = subprocess.run(cmd, capture_output=True)
    try:
        out = p.stdout.decode("utf-8")
    except UnicodeDecodeError:
        out = p.stdout.decode("gbk", errors="replace")
    try:
        err = p.stderr.decode("utf-8")
    except UnicodeDecodeError:
        err = p.stderr.decode("gbk", errors="replace")
    return p.returncode, out + (("\n[stderr]\n" + err) if err.strip() else "")


def write(name, text):
    with open(OUT(name), "w", encoding="utf-8") as f:
        f.write(text)
    print("wrote", name)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------- 1. unit test summary ----------
def unit_tests():
    lines = []
    for variant, label in [("testDebugUnitTest", "A-FINAL debug variant"),
                           ("testAtestUnitTest", "A-TEST atest variant")]:
        d = os.path.join(APP, "app/build/test-results", variant)
        files = sorted(f for f in os.listdir(d) if f.endswith(".xml")) if os.path.isdir(d) else []
        t = f = e = s = 0
        names = []
        for fn in files:
            r = ET.parse(os.path.join(d, fn)).getroot()
            t += int(r.get("tests", 0)); f += int(r.get("failures", 0))
            e += int(r.get("errors", 0)); s += int(r.get("skipped", 0))
            names.append(r.get("name", fn))
        lines.append(f"{variant} ({label}): suites={len(files)} tests={t} "
                     f"failures={f} errors={e} skipped={s}")
        for n in names:
            if "Atest" in n:
                lines.append(f"  - {n}")
    write("11_unit_test_summary.txt", "\n".join(lines) + "\n")


# ---------- 2. kotlin warnings ----------
def kotlin_warnings():
    log = open(OUT("10_host_clean_build.log"), encoding="utf-8", errors="replace").read()
    warns = []
    for ln in log.splitlines():
        m = re.search(r"^w: file:///(.+)$", ln.strip())
        if m:
            warns.append(m.group(1).strip())
    uniq = sorted(set(warns))
    per_file = {}
    for w in uniq:
        path = w.split(":")[0]
        per_file[path] = per_file.get(path, 0) + 1
    lines = [f"unique warnings: {len(uniq)} (occurrences {len(warns)})", ""]
    lines += uniq
    lines += ["", "per-file counts:"]
    for p in sorted(per_file):
        lines.append(f"  {per_file[p]:2d}  {p}")
    lines.append("")
    lines.append("warnings under src/atest or src/testAtest: " +
                 str(sum(1 for w in uniq if "/src/atest/" in w or "/src/testAtest/" in w)))
    write("12_kotlin_warnings.txt", "\n".join(lines) + "\n")


# ---------- 3. APK identity / badging ----------
def apk_identity():
    lines = []
    perms = {}
    for key, apk in APKS.items():
        size = os.path.getsize(apk)
        digest = sha256(apk)
        rc, badging = run([AAPT, "dump", "badging", apk])
        open(OUT({"debug": "21_badging_debug.txt", "release": "21b_badging_release.txt",
                  "atest": "21a_badging_atest.txt"}[key]), "w", encoding="utf-8").write(badging)
        pkg = re.search(r"^package: name='([^']+)' versionCode='([^']+)' versionName='([^']*)'",
                        badging, re.M)
        sdk = re.search(r"^(sdkVersion|targetSdkVersion):'([^']+)'", badging, re.M)
        sdks = dict(re.findall(r"^(sdkVersion|targetSdkVersion):'([^']+)'", badging, re.M))
        rc2, cert = run([APKSIGNER, "verify", "--print-certs", apk])
        certs = re.findall(r"Signer #1 certificate SHA-256 digest: ([0-9a-f]+)", cert)
        rc3, perms_out = run([AAPT, "dump", "permissions", apk])
        plist = sorted(set(re.findall(r"uses-permission: name='([^']+)'", perms_out)))
        perms[key] = plist
        try:
            with zipfile.ZipFile(apk) as z:
                mf = z.read("META-INF/MANIFEST.MF").decode("utf-8", "replace") if "META-INF/MANIFEST.MF" in z.namelist() else ""
        except Exception:
            mf = ""
        lines.append(f"[{key}] path={os.path.relpath(apk, REPO)}")
        lines.append(f"  size_bytes={size}")
        lines.append(f"  sha256={digest}")
        lines.append(f"  package={pkg.groups() if pkg else 'NA'}")
        lines.append(f"  sdkVersion={sdks.get('sdkVersion')} targetSdkVersion={sdks.get('targetSdkVersion')}")
        lines.append(f"  apksigner_rc={rc2} signer_sha256={certs}")
        lines.append(f"  permission_count={len(plist)}")
        lines.append("")
    write("20_apk_identity.txt", "\n".join(lines) + "\n")

    # permission diffs
    diff = []
    base = set(perms["debug"])
    for k in ["release", "atest"]:
        other = set(perms[k])
        diff.append(f"debug vs {k}: added={sorted(other - base)} removed={sorted(base - other)}")
    write("24_permission_diff.txt", "\n".join(diff) + "\n")


# ---------- 4. manifest receivers ----------
def manifest_components():
    summary = []
    detail = []
    for key, apk in APKS.items():
        rc, tree = run([AAPT, "dump", "xmltree", apk, "AndroidManifest.xml"])
        recv = []
        lines = tree.splitlines()
        for i, ln in enumerate(lines):
            if ln.strip().startswith("E: receiver"):
                name = ""
                exported = ""
                for j in range(i + 1, min(i + 12, len(lines))):
                    s = lines[j].strip()
                    if s.startswith("E: ") and not s.startswith("E: receiver"):
                        break
                    m = re.search(r'android:name\(0x[0-9a-f]+\)="([^"]+)"', s)
                    if m and not name:
                        name = m.group(1)
                    m2 = re.search(r'android:exported\(0x[0-9a-f]+\)=\(type 0x12\)0x([0-9a-f]+)', s)
                    if m2 and not exported:
                        exported = "true" if m2.group(1) != "0" else "false"
                recv.append((name, exported))
        atest_hits = re.findall(r'com[./]jinyuni[./]dengbei_care[./]atest[^"\\ ]*', tree)
        summary.append(f"[{key}] receiver_count={len(recv)} atest_name_hits={len(atest_hits)}")
        for n, e in recv:
            summary.append(f"    receiver {n} exported={e}")
        detail.append(f"===== {key}: receivers =====")
        detail += [f"{n} exported={e}" for n, e in recv]
        if atest_hits:
            detail.append("atest hits:")
            detail += sorted(set(atest_hits))
        detail.append("")
    write("23_manifest_summary.txt", "\n".join(summary) + "\n")
    write("23x_manifest_receivers_detail.txt", "\n".join(detail) + "\n")


# ---------- 5. dex marker scan ----------
def dex_markers():
    markers = [
        "com/jinyuni/dengbei_care/atest",
        "com.jinyuni.dengbei_care.atest",
        "TestFeedReceiver",
        "AtestFeedCommand",
        "com.jinyuni.dengbei_care.atest.ENABLE",
        "com.jinyuni.dengbei_care.atest.FEED",
        "TEST_FEED_READING",
        "ATEST_ENABLE",
        "ATEST_FEED",
        "ATEST_INGEST",
        "skipCloudUpload",
    ]
    lines = []
    for key, apk in APKS.items():
        with zipfile.ZipFile(apk) as z:
            dexes = sorted(n for n in z.namelist() if re.match(r"classes\d*\.dex$", n))
            blob = b"".join(z.read(n) for n in dexes)
        lines.append(f"[{key}] dex_files={dexes} total_bytes={len(blob)}")
        for m in markers:
            lines.append(f"  {m}: {blob.count(m.encode('utf-8'))}")
        lines.append("")
    write("22_dex_markers.txt", "\n".join(lines) + "\n")


# ---------- 6. BuildConfig values ----------
def buildconfig():
    lines = []
    for variant in ["debug", "atest", "release"]:
        p = os.path.join(APP, "app/build/generated/source/buildConfig", variant,
                         "com/jinyuni/dengbei_care/BuildConfig.java")
        lines.append(f"===== {variant}: {os.path.relpath(p, REPO)} =====")
        if not os.path.isfile(p):
            lines.append("NOT FOUND")
            lines.append("")
            continue
        txt = open(p, encoding="utf-8").read()
        for ln in txt.splitlines():
            s = ln.strip()
            if any(k in s for k in ["APPLICATION_ID", "BUILD_TYPE", "DEBUG", "VERSION_NAME", "VERSION_CODE", "ATEST_INGEST"]):
                lines.append("  " + s)
        lines.append("")
    write("33_buildconfig_values.txt", "\n".join(lines) + "\n")


# ---------- 7. static source checks ----------
def static_checks():
    lines = []
    ok = True

    # 7.1 test entry files exist only under src/atest and are absent from main
    main_dir = os.path.join(APP, "app/src/main")
    atest_dir = os.path.join(APP, "app/src/atest")
    testatest_dir = os.path.join(APP, "app/src/testAtest")
    for root, dirs, files in os.walk(main_dir):
        for fn in files:
            if fn.endswith(".kt") or fn == "AndroidManifest.xml":
                path = os.path.join(root, fn)
                txt = open(path, encoding="utf-8", errors="replace").read()
                for needle in ["TestFeedReceiver", "AtestFeedCommand", "ATEST_ENABLE", "TEST_FEED_READING", "atest.ENABLE", "atest.FEED"]:
                    if needle in txt:
                        lines.append(f"FAIL main-source-hit {needle} in {os.path.relpath(path, REPO)}")
                        ok = False
    lines.append(f"[main isolation] no TestFeed/AtestFeed/ATEST action identifiers in src/main: "
                 + ("PASS" if ok else "FAIL"))

    # 7.2 test entry source files present only in allowed source sets
    found = []
    for root, dirs, files in os.walk(APP):
        if os.sep + "build" in root:
            continue
        for fn in files:
            if fn in ("TestFeedReceiver.kt", "AtestFeedCommand.kt"):
                found.append(os.path.relpath(os.path.join(root, fn), REPO).replace("\\", "/"))
    lines.append("[entry file locations] " + "; ".join(found))
    allowed = all(("/app/src/atest/" in x) for x in found) and len(found) == 2
    if not allowed:
        ok = False
    lines.append("[entry file locations] only under app/src/atest: " + ("PASS" if allowed else "FAIL"))

    # 7.3 production call sites of processTemperatureHumidityData
    mqtt = os.path.join(APP, "app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt")
    src = open(mqtt, encoding="utf-8").read()
    sig = re.search(r"fun processTemperatureHumidityData\((.*?)\)\s*\{", src, re.S)
    sig_ok = bool(sig) and "skipCloudUpload: Boolean = false" in sig.group(1)
    lines.append("[signature] processTemperatureHumidityData has 'skipCloudUpload: Boolean = false': "
                 + ("PASS" if sig_ok else "FAIL"))
    ok = ok and sig_ok

    # call sites by line
    call_lines = []
    for i, ln in enumerate(src.splitlines(), 1):
        if "processTemperatureHumidityData(" in ln and "fun " not in ln:
            call_lines.append((i, ln.strip()))
    lines.append(f"[call sites] count={len(call_lines)}")
    for i, ln in call_lines:
        ctx = "\n".join(src.splitlines()[i - 1:i + 4])
        passed_skip = "skipCloudUpload" in ctx
        lines.append(f"  line {i}: skipCloudUpload_present={passed_skip} :: {ln}")
    # production call sites must not pass skipCloudUpload (default false)
    prod_ok = all("skipCloudUpload" not in "\n".join(src.splitlines()[i - 1:i + 4]) for i, _ in call_lines)
    lines.append("[call sites] none in MqtttService passes skipCloudUpload: " + ("PASS" if prod_ok else "FAIL"))
    ok = ok and prod_ok

    # 7.4 upload gate
    gate_ok = bool(re.search(r"if \(humistartflag == 1 && !skipCloudUpload\)", src))
    lines.append("[upload gate] 'humistartflag == 1 && !skipCloudUpload': " + ("PASS" if gate_ok else "FAIL"))
    ok = ok and gate_ok

    # 7.5 atest-only call site
    tf = os.path.join(atest_dir, "java/com/jinyuni/dengbei_care/atest/TestFeedReceiver.kt")
    txt = open(tf, encoding="utf-8").read()
    atest_call = "skipCloudUpload = true" in txt and "processTemperatureHumidityData(" in txt
    lines.append("[atest call site] passes skipCloudUpload = true: " + ("PASS" if atest_call else "FAIL"))
    ok = ok and atest_call

    # 7.6 atest manifest only
    am = os.path.join(atest_dir, "AndroidManifest.xml")
    amtxt = open(am, encoding="utf-8").read()
    comps = re.findall(r"<(receiver|activity|service|provider)\b", amtxt)
    lines.append(f"[src/atest manifest] components={comps}")
    only_recv = comps == ["receiver"] and "TestFeedReceiver" in amtxt
    lines.append("[src/atest manifest] only TestFeedReceiver receiver: " + ("PASS" if only_recv else "FAIL"))
    ok = ok and only_recv

    # 7.7 build.gradle atest build type
    g = open(os.path.join(APP, "app/build.gradle.kts"), encoding="utf-8").read()
    checks = {
        'create("atest")': 'create("atest")' in g,
        'initWith(debug)': "initWith(getByName(\"debug\"))" in g,
        'versionNameSuffix "-atest"': 'versionNameSuffix = "-atest"' in g,
        'ATEST_INGEST true in atest': re.search(r'create\("atest"\).*?buildConfigField\("boolean", "ATEST_INGEST", "true"\)', g, re.S) is not None,
        'ATEST_INGEST false in defaultConfig': 'buildConfigField("boolean", "ATEST_INGEST", "false")' in g,
        'applicationId single declaration': g.count("applicationId =") == 1,
    }
    for k, v in checks.items():
        lines.append(f"[build.gradle] {k}: " + ("PASS" if v else "FAIL"))
        ok = ok and v

    # 7.8 main sources do not import atest package / reference BuildConfig.ATEST
    bchits = []
    for root, dirs, files in os.walk(main_dir):
        for fn in files:
            if fn.endswith(".kt"):
                p = os.path.join(root, fn)
                t = open(p, encoding="utf-8", errors="replace").read()
                if "BuildConfig.ATEST" in t or "import com.jinyuni.dengbei_care.atest" in t:
                    bchits.append(os.path.relpath(p, REPO))
    lines.append("[main isolation] BuildConfig.ATEST / atest imports: " + (str(bchits) if bchits else "none PASS"))
    ok = ok and not bchits

    # 7.9 testAtest exists and only contains tests
    tf_files = []
    for root, dirs, files in os.walk(testatest_dir):
        for fn in files:
            tf_files.append(os.path.relpath(os.path.join(root, fn), REPO).replace("\\", "/"))
    lines.append("[testAtest] files: " + "; ".join(sorted(tf_files)))

    lines.append("")
    lines.append("OVERALL: " + ("PASS" if ok else "FAIL"))
    write("30_static_checks.txt", "\n".join(lines) + "\n")
    return ok


if __name__ == "__main__":
    unit_tests()
    kotlin_warnings()
    apk_identity()
    manifest_components()
    dex_markers()
    buildconfig()
    ok = static_checks()
    print("STATIC_CHECKS", "PASS" if ok else "FAIL")
