"""AA-007 A-4 / APP-CI：A-FINAL 与 A-TEST 的 APK 身份、清单与 dex 标记采集。

只读取本轮构建产物，不安装、不连接设备。
输出：20/21/22/23/24/25 号证据文件，内容为实际命令输出或实际字节扫描结果。
"""
import hashlib
import re
import subprocess
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]          # D:\mypro\beiwo2\AIP
APP = ROOT / "dengbei_care" / "app" / "build" / "outputs" / "apk"
BT = Path("D:/mylearn/android_jdk/build-tools/34.0.0")
OUT = Path(__file__).resolve().parent
AAPT = str(BT / "aapt.exe")
APKSIGNER = str(BT / "apksigner.bat")

APKS = {
    "debug": APP / "debug" / "app-debug.apk",       # A-FINAL（assembleDebug）
    "atest": APP / "atest" / "app-atest.apk",       # A-TEST（仅测试输入）
    "release": APP / "release" / "app-release.apk", # A-FINAL（正式构建）
}

MARKERS = [
    "com/jinyuni/dengbei_care/atest",
    "com.jinyuni.dengbei_care.atest",
    "TestFeedReceiver",
    "AtestFeedCommand",
    "com.jinyuni.dengbei_care.atest.ENABLE",
    "com.jinyuni.dengbei_care.atest.FEED",
    "ATEST_INGEST",
    "TEST_FEED_READING",
    "ATEST_ENABLE",
    "ATEST_FEED",
]


def run(cmd: str) -> str:
    p = subprocess.run(cmd, shell=True, capture_output=True, text=True, errors="replace")
    return p.stdout + p.stderr


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def badging(name: str, path: Path) -> str:
    text = run(f'"{AAPT}" dump badging "{path}"')
    (OUT / f"21{'a' if name == 'atest' else 'b' if name == 'release' else ''}_badging_{name}.txt").write_text(
        text, encoding="utf-8"
    )
    return text


def xmltree(name: str, path: Path) -> str:
    text = run(f'"{AAPT}" dump xmltree "{path}" AndroidManifest.xml')
    suffix = {"debug": "", "atest": "a", "release": "b"}[name]
    (OUT / f"23{suffix}_manifest_{name}.txt").write_text(text, encoding="utf-8")
    return text


def dex_markers(path: Path) -> dict:
    counts = {m: 0 for m in MARKERS}
    with zipfile.ZipFile(path) as z:
        for entry in z.namelist():
            if re.fullmatch(r"classes\d*\.dex", entry):
                data = z.read(entry).decode("latin-1")
                for m in MARKERS:
                    counts[m] += data.count(m)
    return counts


def permissions(badging_text: str):
    return sorted(set(re.findall(r"uses-permission: name='([^']+)'", badging_text)))


def main() -> None:
    identity = ["# A-FINAL / A-TEST APK 身份（本轮构建产物，实际字节）", ""]
    marker_lines = ["# dex 标记扫描（解包 classes*.dex，按字节计数）", ""]
    manifest_summary = ["# 合并后清单摘要（aapt dump xmltree）", ""]
    signer_lines = ["# apksigner verify --print-certs", ""]
    badging_texts = {}
    perms = {}

    for name, path in APKS.items():
        assert path.is_file(), f"missing APK: {path}"
        digest = sha256(path)
        size = path.stat().st_size
        text = badging(name, path)
        badging_texts[name] = text
        pkg = re.search(r"package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'", text)
        sdk = re.search(r"sdkVersion:'([^']+)'", text)
        target = re.search(r"targetSdkVersion:'([^']+)'", text)
        identity += [
            f"## {name}",
            f"path={path.relative_to(ROOT).as_posix()}",
            f"size_bytes={size}",
            f"sha256={digest}",
            f"applicationId={pkg.group(1) if pkg else '?'}",
            f"versionCode={pkg.group(2) if pkg else '?'}",
            f"versionName={pkg.group(3) if pkg else '?'}",
            f"minSdk={sdk.group(1) if sdk else '?'} targetSdk={target.group(1) if target else '?'}",
            "",
        ]

        counts = dex_markers(path)
        marker_lines.append(f"## {name} ({path.name})")
        for m in MARKERS:
            marker_lines.append(f"{m} = {counts[m]}")
        marker_lines.append("")

        manifest = xmltree(name, path)
        receivers = len(re.findall(r"E: receiver \(", manifest))
        atest_marks = manifest.count("atest")
        testfeed = manifest.count("TestFeedReceiver")
        perms[name] = permissions(text)
        manifest_summary += [
            f"## {name}",
            f"receivers={receivers}",
            f"'atest'_occurrences={atest_marks}",
            f"'TestFeedReceiver'_occurrences={testfeed}",
            f"permissions={len(perms[name])}",
            "",
        ]

        signer_lines += [f"## {name}", run(f'"{APKSIGNER}" verify --print-certs "{path}"').strip(), ""]

    (OUT / "20_apk_identity.txt").write_text("\n".join(identity), encoding="utf-8")
    (OUT / "22_dex_markers.txt").write_text("\n".join(marker_lines), encoding="utf-8")
    (OUT / "23c_manifest_summary.txt").write_text("\n".join(manifest_summary), encoding="utf-8")
    (OUT / "25_apksigner_verify.txt").write_text("\n".join(signer_lines), encoding="utf-8")

    diff = ["# 权限集合差异（A-FINAL 基准）", ""]
    base = perms["debug"]
    for name in ("atest", "release"):
        only_base = sorted(set(base) - set(perms[name]))
        only_other = sorted(set(perms[name]) - set(base))
        diff += [
            f"## debug vs {name}",
            f"debug_only={only_base}",
            f"{name}_only={only_other}",
            "",
        ]
    diff.append("## debug 权限清单")
    diff += base
    (OUT / "24_permission_diff.txt").write_text("\n".join(diff), encoding="utf-8")

    print("written:", ", ".join(p.name for p in sorted(OUT.glob("2*.txt"))))


if __name__ == "__main__":
    main()
