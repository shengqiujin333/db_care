#!/usr/bin/env python3
"""Append the BLE re-verification evidence files to file_manifest.txt (idempotent)."""
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = os.path.join(ROOT, "file_manifest.txt")


def purpose(rel):
    low = rel.lower()
    if rel.endswith("test_report.md"):
        return "iOS BLE 修复复验报告：D1/D2 修复验证、真机条件核查未通过与未执行项"
    if rel.endswith("evidence_test.yaml"):
        return "软件验证 TestEvidence 指针（指向 test_report.md）"
    if rel.endswith("mac_source_sync_check.py"):
        return "测试脚本：本地与 Mac 源树逐文件 SHA-256 一致性比对（凭据仅从环境变量读取）"
    if rel.endswith("static_checks.py"):
        return "测试脚本：GATT/0xA1/超时/AES 同值/无 MTU/观察修复/本地展示的只读静态核对"
    if rel.endswith("update_evidence_manifest.py") or rel.endswith("verify_manifest_consistency.py"):
        return "测试脚本：证据登记与 file_manifest.txt 只读一致性核对"
    if "independent_tests" in low and rel.endswith("Package.swift"):
        return "独立验证包：仅通过路径依赖引用交付的 AiShouHuCore，不进入 App 构建"
    if "independent_tests" in low and rel.endswith(".swift"):
        return "独立复验用例：BLE state_order/解码/0xA1/调度/转发与本地展示缓存"
    if "uitest_harness_tester" in low and rel.endswith("project.pbxproj"):
        return "测试侧独立 UI 测试工程（不进入产品构建）"
    if "uitest_harness_tester" in low and rel.endswith(".xcscheme"):
        return "测试侧独立 UI 测试 scheme"
    if "uitest_harness_tester" in low and rel.endswith("TesterShellUITests.swift"):
        return "测试侧 UI 用例：扫描状态是否在界面可观察（修复前后同一判据）"
    if "uitest_harness_tester" in low and rel.endswith(".sh"):
        return "测试脚本：模拟器安装与扫描状态 UI 用例执行"
    if rel.startswith("evidence/ios_ble_reverify_20261202/logs/"):
        return "原始日志/输出：BLE 修复复验与真机条件核查"
    if rel.startswith("evidence/ios_ble_reverify_20261202/screenshots/"):
        return "运行时截图：iOS 模拟器界面实测（修复前后）"
    return "iOS BLE 修复复验证据"


def main():
    with open(MANIFEST, encoding="utf-8") as fh:
        lines = fh.readlines()
    known = set()
    for line in lines:
        path = line.split("|", 1)[0].strip().replace("\\", "/")
        if path:
            known.add(path)

    base = os.path.join(ROOT, "evidence", "ios_ble_reverify_20261202")
    new = []
    for cur, _dirs, files in os.walk(base):
        for f in files:
            rel = os.path.relpath(os.path.join(cur, f), ROOT).replace("\\", "/")
            if rel not in known:
                new.append(rel)
    new.sort()

    with open(MANIFEST, "a", encoding="utf-8", newline="") as fh:
        for rel in new:
            fh.write("%s | active | %s\n" % (rel, purpose(rel)))
    print("appended", len(new))
    for rel in new:
        print(rel)


if __name__ == "__main__":
    main()
