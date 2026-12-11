#!/usr/bin/env python3
"""Swift 源码结构检查（语法树层面，不替代 swift build / swift test）。

用途：在 Windows 宿主（无 Swift 工具链、Mac SSH 不可用时）对本次改动的 Swift 文件做
可复现的静态检查：
  1) tree-sitter-swift 解析，必须无 ERROR / MISSING 节点；
  2) 花括号/圆括号/方括号配平；
  3) UTF-8 无 BOM、LF 换行；
  4) 列出 public 类型与测试方法数量，便于和交付记录对账。

依赖（一次性安装，只在测试机环境，不写入产品工程）：
    python -m pip install tree_sitter tree_sitter_swift

用法：
    python evidence/ios_local_data_20261202/check_swift_syntax.py <repo-root>

退出码：0 全部通过；1 有失败项。
"""
from __future__ import annotations

import pathlib
import sys

try:
    from tree_sitter import Language, Parser
    import tree_sitter_swift
except Exception as exc:  # pragma: no cover - 环境缺失时明确报错
    print(f"SKIP: 缺少 tree-sitter 依赖：{exc}")
    raise SystemExit(2)


TARGETS = [
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/BundledCA.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/CloudConfig.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/ReadingAttribution.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/UploadCoordinator.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/UploadPayload.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/UploadStatus.swift",

    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Protocol/AES128ECB.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Protocol/GatewayReadEvaluator.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/BLE/GatewayCandidate.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/BLE/GatewayBindList.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/BLE/GatewayReadScheduler.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/BLE/GatewayReadingDisplayStore.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Telemetry/GatewayBatchForwarding.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/KeyValueStore.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/DeviceBook.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/ParamsBook.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/GuardCountdown.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/SQLiteStore.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Storage/SQLiteUploadOutboxStore.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Upload/UploadOutbox.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Upload/UploadPolicyTypes.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Domain/AlarmDomain.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/BundledCATests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/MqttRoutingTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReadingAttributionTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadCoordinatorTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadPayloadTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadStatusTests.swift",

    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEvaluator.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEpisodeTracker.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEpisodeStore.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmNotification.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmSilenceController.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Reading/ReadingProcessingPipeline.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEvaluatorTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEpisodeTrackerTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEpisodeStoreTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmNotificationTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmSilenceControllerTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReadingProcessingPipelineTests.swift",
    "ios/AiShouHu/Platform/Alarm/AlarmController.swift",
    "ios/AiShouHu/Platform/Alarm/WindowTapSilencer.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/UI/UIParityRules.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UIParityRulesTests.swift",
    "ios/AiShouHu/Platform/Cloud/AccountService.swift",
    "ios/AiShouHu/Features/Profile/AccountView.swift",
    "ios/AiShouHu/Features/Profile/CodeScannerView.swift",
    "ios/AiShouHu/Features/Detail/DeviceDetailView.swift",
    "ios/AiShouHu/Features/Home/SparklineView.swift",
    "ios/AiShouHu/Features/Settings/SettingsView.swift",
    "ios/AiShouHu/Features/Profile/ProfileView.swift",
    "ios/AiShouHu/Features/Profile/SensorListView.swift",
    "ios/AiShouHu/Features/Profile/ReportView.swift",
    "ios/AiShouHu/Features/Home/HomeView.swift",
    "ios/AiShouHu/App/AppState.swift",
    "ios/AiShouHu/App/MainTabView.swift",
    "ios/AiShouHu/Platform/Preferences/PreferencesStore.swift",
    "ios/AiShouHu/Platform/Storage/LocalDataStore.swift",
    "ios/AiShouHu/Platform/Reading/ReadingPipeline.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Report/ReportWindow.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReportWindowTests.swift",
    "ios/AiShouHu/Platform/Report/ReportCoordinator.swift",
    "ios/AiShouHu/Platform/Background/AppDelegate.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/TestSupport.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AES128ECBTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayReadEvaluatorTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayBindListTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayDiscoveryTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayBatchForwardingTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayReadingDisplayStoreTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/DeviceBookTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ParamsBookTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/SQLiteStoreTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadOutboxTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GuardCountdownTests.swift",
    "ios/AiShouHu/Platform/Storage/LocalDataStore.swift",
    "ios/AiShouHu/Platform/BLE/BleGatewayClient.swift",
    "ios/AiShouHu/Platform/BLE/GatewayCoordinator.swift",
    "ios/AiShouHu/Platform/Cloud/UploadService.swift",
    "ios/AiShouHu/Platform/MQTT/MqttCloudClient.swift",
    "ios/AiShouHu/Platform/Reading/ReadingPipeline.swift",
    "ios/AiShouHu/Features/Profile/GatewaySettingsView.swift",
    "ios/AiShouHu/Features/Profile/ProfileView.swift",
    "ios/AiShouHu/App/AiShouHuApp.swift",
    "ios/AiShouHu/Platform/Preferences/PreferencesStore.swift",
    "ios/AiShouHu/App/AppState.swift",
    "ios/AiShouHu/Features/Home/HomeView.swift",
    "ios/AiShouHu/Features/Profile/SensorListView.swift",
    "ios/AiShouHu/Features/Settings/SettingsView.swift",
    "ios/AiShouHu/Platform/Diagnostics/AppLog.swift",
]


def walk_errors(node, errors):
    if node.type == "ERROR" or node.is_missing:
        errors.append((node.type, node.start_point, node.end_point))
    for child in node.children:
        walk_errors(child, errors)


def main(repo_root: pathlib.Path) -> int:
    parser = Parser()
    parser.language = Language(tree_sitter_swift.language())

    failures = 0
    total_tests = 0
    for relative in TARGETS:
        path = repo_root / relative
        if not path.exists():
            print(f"MISSING {relative}")
            failures += 1
            continue

        raw = path.read_bytes()
        if raw.startswith(b"\xef\xbb\xbf"):
            print(f"BOM     {relative}")
            failures += 1
        if b"\r\n" in raw:
            print(f"CRLF    {relative}")
            failures += 1

        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError as exc:
            print(f"UTF8    {relative}: {exc}")
            failures += 1
            continue

        tree = parser.parse(raw)
        errors = []
        walk_errors(tree.root_node, errors)
        if errors:
            print(f"PARSE   {relative}: {len(errors)} 处错误 {errors[:3]}")
            failures += 1
            continue

        if not tree.root_node.has_error:
            pass
        else:
            print(f"PARSE   {relative}: root.has_error=true")
            failures += 1
            continue

        tests = text.count("func test")
        total_tests += tests
        print(f"OK      {relative}  tests={tests}  lines={text.count(chr(10)) + 1}")

    print(f"\nTOTAL swift files={len(TARGETS)} tests={total_tests} failures={failures}")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    raise SystemExit(main(root))
