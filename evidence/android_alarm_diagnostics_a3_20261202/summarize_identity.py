"""A-3 证据辅助脚本：生成本次构建的身份/权限/组件/排除核查摘要（只读本地产物）。

输入均为本目录已保存的 aapt 输出与 dex 标记扫描结果：
  21_badging_debug.txt / 21a_badging_atest.txt     -> versionCode/versionName/权限集合
  23_manifest_debug.txt / 23a_manifest_atest.txt   -> receiver 数、atest 组件标记
  22_dex_markers_debug.txt / 22a_dex_markers_atest.txt -> dex 符号标记
"""
import re
import sys
from pathlib import Path

OUT = Path(__file__).resolve().parent


def badging(name):
    text = (OUT / name).read_text(encoding="utf-8", errors="replace")
    code = re.search(r"versionCode='([^']+)'", text)
    vname = re.search(r"versionName='([^']+)'", text)
    perms = sorted(set(re.findall(r"uses-permission: name='([^']+)'", text)))
    return {
        "versionCode": code.group(1) if code else "?",
        "versionName": vname.group(1) if vname else "?",
        "permissions": perms,
    }


def component(name):
    text = (OUT / name).read_text(encoding="utf-8", errors="replace")
    return {
        "receivers": text.count("E: receiver"),
        "atest": text.count("atest"),
        "test_feed_receiver": text.count("TestFeedReceiver"),
        "permissions": text.count("E: uses-permission"),
    }


def main():
    d = badging("21_badging_debug.txt")
    a = badging("21a_badging_atest.txt")
    dc = component("23_manifest_debug.txt")
    ac = component("23a_manifest_atest.txt")

    lines = []
    lines.append("variant            versionCode  versionName   permissions  receivers  atest组件标记")
    lines.append("debug(A-FINAL)     %-12s %-13s %-12d %-10d %d" % (
        d["versionCode"], d["versionName"], len(d["permissions"]), dc["receivers"], dc["atest"]))
    lines.append("atest(A-TEST)      %-12s %-13s %-12d %-10d %d" % (
        a["versionCode"], a["versionName"], len(a["permissions"]), ac["receivers"], ac["atest"]))
    lines.append("")
    lines.append("permission diff (debug vs atest): %s" % (
        sorted(set(d["permissions"]) ^ set(a["permissions"])) or "none"))
    lines.append("debug 含 TestFeedReceiver: %s" % (dc["test_feed_receiver"] != 0))
    lines.append("atest 含 TestFeedReceiver: %s" % (ac["test_feed_receiver"] != 0))
    diag = [p for p in d["permissions"] if "USAGE" in p or "LOGS" in p or "NOTIFICATION_LISTENER" in p]
    lines.append("诊断相关特权权限（debug）: %s" % (diag or "none"))
    lines.append("既有 POST_NOTIFICATIONS 未被改动: %s" % (
        "android.permission.POST_NOTIFICATIONS" in d["permissions"]))
    for name in ("22_dex_markers_debug.txt", "22a_dex_markers_atest.txt"):
        p = OUT / name
        if p.exists():
            lines.append("")
            lines.append("-- %s" % name)
            lines.extend(p.read_text(encoding="utf-8", errors="replace").splitlines())
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    sys.exit(main())
