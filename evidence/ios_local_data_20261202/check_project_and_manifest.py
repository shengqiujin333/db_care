#!/usr/bin/env python3
"""Xcode 工程与文件清单的机械检查（不替代 Xcode 构建）。

检查项：
  A. project.pbxproj：花括号配平；所有 24 位对象 ID 引用都有定义；定义不重复。
  B. 本次新增/修改的 app 源码文件在 PBXFileReference/PBXGroup/PBXBuildFile/Sources 中齐全。
  C. file_manifest.txt 中本次涉及的新增路径真实存在于工作区。
  D. Info.plist / entitlements / Base.xcconfig 关键键未被本轮改动破坏（只读比对）。

用法：
    python evidence/ios_local_data_20261202/check_project_and_manifest.py <repo-root>
退出码：0 通过；1 有失败项。
"""
from __future__ import annotations

import plistlib
import pathlib
import re
import sys

ID_RE = re.compile(r"\bAB[0-9A-F]{22}\b")
DEF_RE = re.compile(r"^\t\t(AB[0-9A-F]{22})\s*/\*.*?\*/\s*=\s*\{", re.MULTILINE)
DEF_RE_NO_COMMENT = re.compile(r"^\t\t(AB[0-9A-F]{22})\s*=\s*\{", re.MULTILINE)

APP_FILES = [
    "LocalDataStore.swift",
    "BleGatewayClient.swift",
    "GatewayCoordinator.swift",
    "PreferencesStore.swift",
    "AppState.swift",
    "AiShouHuApp.swift",
    "HomeView.swift",
    "SensorListView.swift",
    "SettingsView.swift",
    "GatewaySettingsView.swift",
    "ProfileView.swift",
    "UploadService.swift",
    "MqttCloudClient.swift",
    "ReadingPipeline.swift",
    "AppLog.swift",
]

MANIFEST_PATHS = [
    "ios/AiShouHu/Platform/Storage/LocalDataStore.swift",
    "ios/AiShouHu/Platform/BLE/BleGatewayClient.swift",
    "ios/AiShouHu/Platform/BLE/GatewayCoordinator.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Protocol/AES128ECB.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Protocol/GatewayReadEvaluator.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/BLE/GatewayCandidate.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/BLE/GatewayBindList.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/BundledCA.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/CloudConfig.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/ReadingAttribution.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/UploadCoordinator.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/UploadPayload.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Cloud/UploadStatus.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/BundledCATests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/MqttRoutingTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReadingAttributionTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadCoordinatorTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadPayloadTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadStatusTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/Fixtures/jd-ca.crt",
    "ios/AiShouHu/Resources/jd-ca.crt",
    "ios/AiShouHu/Platform/Cloud/UploadService.swift",
    "ios/AiShouHu/Platform/MQTT/MqttCloudClient.swift",
    "ios/AiShouHu/Platform/Reading/ReadingPipeline.swift",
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
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/TestSupport.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/DeviceBookTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ParamsBookTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/SQLiteStoreTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadOutboxTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GuardCountdownTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AES128ECBTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayReadEvaluatorTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayBindListTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayDiscoveryTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayBatchForwardingTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/GatewayReadingDisplayStoreTests.swift",
]


def strip_strings(text: str) -> str:
    """把双引号字符串内容清空，避免把字符串里的花括号/ID 当结构。"""
    return re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)


def main(root: pathlib.Path) -> int:
    failures = 0
    pbxproj = root / "ios/AiShouHu.xcodeproj/project.pbxproj"
    text = pbxproj.read_text(encoding="utf-8")
    structural = strip_strings(text)

    if structural.count("{") != structural.count("}"):
        print(f"FAIL braces: {{={structural.count('{')} }}={structural.count('}')}")
        failures += 1
    else:
        print(f"OK   braces balanced ({structural.count('{')} pairs)")

    definitions = DEF_RE.findall(text) + DEF_RE_NO_COMMENT.findall(text)
    duplicates = {item for item in definitions if definitions.count(item) > 1}
    if duplicates:
        print(f"FAIL duplicate definitions: {sorted(duplicates)}")
        failures += 1
    else:
        print(f"OK   object definitions unique ({len(definitions)})")

    referenced = set(ID_RE.findall(structural))
    defined = set(definitions)
    missing = sorted(referenced - defined)
    if missing:
        print(f"FAIL referenced but undefined: {missing}")
        failures += 1
    else:
        print(f"OK   all {len(referenced)} referenced IDs are defined")

    sources_block = re.search(r"PBXSourcesBuildPhase section(.*?)End PBXSourcesBuildPhase", text, re.S)
    if not sources_block:
        print("FAIL Sources build phase missing")
        failures += 1
        sources = ""
    else:
        sources = sources_block.group(1)

    for name in APP_FILES:
        file_ref_ok = f"/* {name} */ = {{isa = PBXFileReference" in text
        build_file_ok = f"/* {name} in Sources */ = {{isa = PBXBuildFile" in text
        in_sources = f"/* {name} in Sources */" in sources
        on_disk = any(root.glob(f"ios/AiShouHu/**/{name}"))
        ok = file_ref_ok and build_file_ok and in_sources and on_disk
        print(
            f"{'OK  ' if ok else 'FAIL'} app file {name}: ref={file_ref_ok} "
            f"build={build_file_ok} sources={in_sources} disk={on_disk}"
        )
        if not ok:
            failures += 1

    manifest = (root / "file_manifest.txt").read_text(encoding="utf-8")
    for relative in MANIFEST_PATHS:
        exists = (root / relative).exists()
        listed = relative in manifest
        ok = exists and listed
        print(f"{'OK  ' if ok else 'FAIL'} manifest {relative}: exists={exists} listed={listed}")
        if not ok:
            failures += 1

    info = plistlib.loads((root / "ios/AiShouHu/Resources/Info.plist").read_bytes())
    required_info = [
        "NSBluetoothAlwaysUsageDescription",
        "NSCameraUsageDescription",
        "UIBackgroundModes",
        "BGTaskSchedulerPermittedIdentifiers",
        "NSAppTransportSecurity",
    ]
    missing_info = [key for key in required_info if key not in info]
    print(f"{'OK  ' if not missing_info else 'FAIL'} Info.plist keys: missing={missing_info}")
    failures += 1 if missing_info else 0

    entitlements = plistlib.loads((root / "ios/AiShouHu/Resources/AiShouHu.entitlements").read_bytes())
    print(f"{'OK  ' if entitlements == {} else 'FAIL'} entitlements is empty dict: {entitlements}")
    failures += 1 if entitlements != {} else 0

    xcconfig = (root / "ios/Config/Base.xcconfig").read_text(encoding="utf-8")
    for needle in ["IPHONEOS_DEPLOYMENT_TARGET = 14.0", "PRODUCT_BUNDLE_IDENTIFIER"]:
        ok = needle in xcconfig
        print(f"{'OK  ' if ok else 'FAIL'} Base.xcconfig contains {needle!r}")
        if not ok:
            failures += 1

    print(f"\nfailures={failures}")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    raise SystemExit(main(root))
