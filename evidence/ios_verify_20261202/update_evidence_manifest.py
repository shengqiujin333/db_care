#!/usr/bin/env python3
"""Append newly created verification evidence files to file_manifest.txt (idempotent)."""
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = os.path.join(ROOT, "file_manifest.txt")


def purpose(rel):
    low = rel.lower()
    if rel.endswith("test_report.md"):
        return "iOS 基线独立复验报告：Mac 构建/宿主测试/SPM/模拟器运行时逐项结论与证据索引"
    if rel.endswith("evidence_test.yaml"):
        return "软件验证 TestEvidence 指针（指向 test_report.md）"
    if rel.endswith("mac_source_sync_check.py"):
        return "测试脚本：本地与 Mac 源树逐文件 SHA-256 一致性比对（凭据仅从环境变量读取）"
    if rel.endswith("update_evidence_manifest.py"):
        return "测试脚本：把本次复验新增证据补登到 file_manifest.txt"
    if rel.endswith("verify_manifest_consistency.py"):
        return "测试脚本：只读核对 file_manifest.txt 路径存在性、重复项与证据目录覆盖"
    if rel.endswith("mac_xcodebuild_app_debug.log"):
        return "原始日志：原失败 xcodebuild 命令构建（BUILD SUCCEEDED）"
    if rel.endswith("mac_swift_test.log"):
        return "原始日志：AiShouHuCore swift test（21 tests / 0 failures）"
    if rel.endswith("mac_spm_resolve.log"):
        return "原始日志：xcodebuild -resolvePackageDependencies 解析版本"
    if rel.endswith("mac_show_build_settings.log"):
        return "原始日志：xcodebuild -showBuildSettings"
    if rel.endswith("mac_built_app_info_plist.txt"):
        return "原始输出：构建产物 Info.plist"
    if rel.endswith("mac_simulator_build.log"):
        return "原始日志：模拟器 Debug 构建（BUILD SUCCEEDED）"
    if rel.endswith("mac_uitest_run.log"):
        return "原始日志：5 个独立 UI 用例执行汇总（TOTAL_FAILED_TESTS=0）"
    if rel.startswith("evidence/ios_verify_20261202/logs/mac_uitest_test"):
        return "原始日志：单个模拟器 UI 用例执行记录"
    if "/screenshots/" in low:
        return "运行时截图：iOS 模拟器界面实测"
    if rel.endswith("project.pbxproj"):
        return "测试侧独立 UI 测试工程（不进入产品构建）"
    if rel.endswith("TesterUITests.xcscheme"):
        return "测试侧独立 UI 测试 scheme"
    if rel.endswith("TesterShellUITests.swift"):
        return "测试侧独立 UI 用例源码：隐私/权限/三页签/空态/无伪造读数/法律文本"
    if rel.endswith("run_tester_uitests.sh"):
        return "测试脚本：模拟器构建、逐用例全新安装并执行 UI 测试"
    if rel.endswith("seed_prefs_tester.py"):
        return "测试夹具：为设备卡片用例写入 UserDefaults"
    return "iOS 基线独立复验证据"


def main():
    with open(MANIFEST, encoding="utf-8") as fh:
        lines = fh.readlines()
    known = set()
    for line in lines:
        p = line.split("|", 1)[0].strip().replace("\\", "/")
        if p:
            known.add(p)

    for i, line in enumerate(lines):
        if line.startswith("evidence/ios_verify_20261202/interim_verification_20261202.md |"):
            lines[i] = ("evidence/ios_verify_20261202/interim_verification_20261202.md | active | "
                        "等待凭据阶段历史中间记录；结论已被 test_report.md 取代\n")

    base = os.path.join(ROOT, "evidence", "ios_verify_20261202")
    new = []
    for cur, _dirs, files in os.walk(base):
        for f in files:
            rel = os.path.relpath(os.path.join(cur, f), ROOT).replace("\\", "/")
            if rel not in known:
                new.append(rel)
    new.sort()

    with open(MANIFEST, "w", encoding="utf-8", newline="") as fh:
        fh.writelines(lines)
        for rel in new:
            fh.write("%s | active | %s\n" % (rel, purpose(rel)))
    print("appended", len(new))
    for rel in new:
        print(rel)


if __name__ == "__main__":
    main()
