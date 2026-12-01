"""A-3 证据辅助脚本：扫描 APK 内 classes*.dex 的字节标记（只读本地构建产物）。

用途：
  1. 证明 A-3 诊断类确实进入正式构建（debug/A-FINAL）与测试构建（atest）；
  2. 回归证明 A-4 的测试入口仍被正式构建排除（`com/jinyuni/dengbei_care/atest` 等标记为 0）。

用法：python scan_apk_markers.py <apk> <label> <marker> [<marker> ...]
"""
import sys
import zipfile

MARKERS = [
    "com/jinyuni/dengbei_care/diag/PrefsAudit",
    "com/jinyuni/dengbei_care/diag/NotificationAudit",
    "com/jinyuni/dengbei_care/diag/BleCycleSummary",
    "com/jinyuni/dengbei_care/diag/BleCycleTracker",
    "zhendongalarm",
    "xianglingalarm",
    "dashboard_global_save",
    "dashboard_device_save",
    "device_init_from_global",
    "first_run_defaults",
    "notifications_disabled",
    "channel_importance_none",
    "BleCycleSummary",
    "com/jinyuni/dengbei_care/atest",
    "TestFeedReceiver",
    "AtestFeedCommand",
    "atest.ENABLE",
    "atest.FEED",
]


def main(argv):
    apk, label = argv[1], argv[2]
    markers = argv[3:] or MARKERS
    blob = b""
    with zipfile.ZipFile(apk) as z:
        for name in z.namelist():
            if name.startswith("classes") and name.endswith(".dex"):
                blob += z.read(name)
    print("[%s] %s" % (label, apk))
    for m in markers:
        print("%-52s %d" % (m, blob.count(m.encode("utf-8"))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
