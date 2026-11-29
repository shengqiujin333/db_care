#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Independent static verification of the iOS project-scaffold item.

Checks only what can be verified on the Windows host without Xcode/Swift.
Mac-only checks (xcodebuild -list, swift test) are explicitly recorded as
NOT_EXECUTED elsewhere and are never reported as passing here.

Usage: python verify_ios_scaffold.py <repo_root>
Exit code: 0 if every executed check passes, 1 otherwise.
"""
import json
import os
import plistlib
import re
import sys
import xml.etree.ElementTree as ET

REPO = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
IOS = os.path.join(REPO, "ios")
results = []


def check(name, ok, detail=""):
    detail = "" if detail == "" else str(detail)
    results.append((name, bool(ok), detail))
    print(("PASS " if ok else "FAIL ") + name + (" :: " + detail if detail else ""))


def read(path):
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


# ---------- 1. required tree ----------
required_paths = [
    "ios/AiShouHu.xcodeproj/project.pbxproj",
    "ios/AiShouHu.xcodeproj/xcshareddata/xcschemes/AiShouHu.xcscheme",
    "ios/AiShouHu.xcodeproj/project.xcworkspace/contents.xcworkspacedata",
    "ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
    "ios/AiShouHu/App/AiShouHuApp.swift",
    "ios/AiShouHu/App/AppState.swift",
    "ios/AiShouHu/App/MainTabView.swift",
    "ios/AiShouHu/App/PrivacyConsentView.swift",
    "ios/AiShouHu/Resources/Info.plist",
    "ios/AiShouHu/Resources/AiShouHu.entitlements",
    "ios/Packages/AiShouHuCore/Package.swift",
    "ios/Config/Base.xcconfig",
    "ios/Config/Signing.example.xcconfig",
    "scripts/ios/sync_to_mac.sh",
    "scripts/ios/run_core_tests_on_mac.sh",
    "scripts/ios/build_install_on_mac.sh",
]
missing = [p for p in required_paths if not os.path.isfile(os.path.join(REPO, p))]
check("required project tree exists", not missing, "missing=%s" % missing)

# ---------- 2. Info.plist ----------
info = plistlib.load(open(os.path.join(IOS, "AiShouHu/Resources/Info.plist"), "rb"))
check("Info.plist NSBluetoothAlwaysUsageDescription",
      bool(info.get("NSBluetoothAlwaysUsageDescription")))
check("Info.plist NSCameraUsageDescription",
      bool(info.get("NSCameraUsageDescription")))
bg = set(info.get("UIBackgroundModes", []))
need_bg = {"bluetooth-central", "audio", "fetch", "processing"}
check("Info.plist UIBackgroundModes", need_bg <= bg, "got=%s" % sorted(bg))
bgids = info.get("BGTaskSchedulerPermittedIdentifiers", [])
check("Info.plist BGTaskSchedulerPermittedIdentifiers",
      len(bgids) == 2 and all("$(PRODUCT_BUNDLE_IDENTIFIER)" in x for x in bgids),
      str(bgids))
ats = info.get("NSAppTransportSecurity", {})
check("Info.plist ATS NSAllowsArbitraryLoads=true",
      ats.get("NSAllowsArbitraryLoads") is True, str(ats))
forbidden = [
    "NSLocationWhenInUseUsageDescription",
    "NSLocationAlwaysAndWhenInUseUsageDescription",
    "NSLocationAlwaysUsageDescription",
    "NSHealthShareUsageDescription",
    "NSHealthUpdateUsageDescription",
    "NSMicrophoneUsageDescription",
    "NSContactsUsageDescription",
    "NSCalendarsUsageDescription",
    "NSPhotoLibraryUsageDescription",
]
leak = [k for k in forbidden if k in info]
check("Info.plist has no unused location/health/mic permissions", not leak, str(leak))
check("Info.plist portrait-only",
      info.get("UISupportedInterfaceOrientations") == ["UIInterfaceOrientationPortrait"])

# ---------- 3. entitlements ----------
ent = plistlib.load(open(os.path.join(IOS, "AiShouHu/Resources/AiShouHu.entitlements"), "rb"))
check("entitlements is empty (no push/critical-alert/app-groups)", ent == {}, str(ent))

# ---------- 4. Package.swift ----------
pkg = read(os.path.join(IOS, "Packages/AiShouHuCore/Package.swift"))
check("Core platform iOS 14", ".iOS(.v14)" in pkg)
check("Core platform macOS 11", ".macOS(.v11)" in pkg)
check("Core declares no external dependencies", re.search(r"dependencies:\s*\[\s*\]", pkg) is not None)
check("Core has library + test target",
      ".library(" in pkg and ".testTarget(" in pkg)

# ---------- 5. Package.resolved ----------
resolved = json.load(open(os.path.join(
    IOS, "AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved")))
pins = {p["identity"]: p for p in resolved.get("pins", [])}
check("Package.resolved pins CocoaMQTT 2.4.2",
      pins.get("cocoamqtt", {}).get("state", {}).get("version") == "2.4.2")
check("Package.resolved only expected 3 pins",
      set(pins) == {"cocoamqtt", "starscream", "mqttcocoaasyncsocket"}, sorted(pins))
check("CocoaMQTT source is emqx upstream",
      pins.get("cocoamqtt", {}).get("location") == "https://github.com/emqx/CocoaMQTT.git")

# ---------- 6. pbxproj ----------
pbx = read(os.path.join(IOS, "AiShouHu.xcodeproj/project.pbxproj"))
check("pbxproj CocoaMQTT exactVersion 2.4.2",
      "kind = exactVersion;" in pbx and "version = 2.4.2;" in pbx)
check("pbxproj only one remote package reference",
      pbx.count("isa = XCRemoteSwiftPackageReference;") == 1)
check("pbxproj local package = Packages/AiShouHuCore",
      "relativePath = Packages/AiShouHuCore;" in pbx)
check("pbxproj target/source configs use Base.xcconfig",
      pbx.count("baseConfigurationReference = AB0000000000000000001016 /* Base.xcconfig */;") == 2)
check("pbxproj has no hard-coded deployment/bundle settings in buildSettings blocks",
      "IPHONEOS_DEPLOYMENT_TARGET" not in pbx and "PRODUCT_BUNDLE_IDENTIFIER =" not in pbx)

# object IDs unique and defined (top-level objects are indented with exactly two tabs;
# TargetAttributes uses the same ID as a dictionary key but is not a new object)
ids = re.findall(r"^\t\t([A-F0-9]{24})\s*(?:/\*.*?\*/\s*)?=\s*\{", pbx, re.M)
check("pbxproj object IDs unique", len(ids) == len(set(ids)),
      "n=%d unique=%d" % (len(ids), len(set(ids))))
all_defined = set(ids)
refs = set(re.findall(r"\b([A-F0-9]{24})\b", pbx))
undefined = sorted(r for r in refs if r not in all_defined)
check("pbxproj every referenced ID is defined", not undefined, str(undefined))
check("pbxproj braces balanced", pbx.count("{") == pbx.count("}"))

# target + scheme
m = re.search(r"([A-F0-9]{24}) /\* AiShouHu \*/ = \{\s*isa = PBXNativeTarget;", pbx)
target_id = m.group(1) if m else None
scheme = ET.parse(os.path.join(IOS, "AiShouHu.xcodeproj/xcshareddata/xcschemes/AiShouHu.xcscheme")).getroot()
blueprints = {e.get("BlueprintIdentifier") for e in scheme.iter("BuildableReference")}
check("scheme BuildableReference matches app target",
      target_id is not None and blueprints == {target_id}, "target=%s scheme=%s" % (target_id, blueprints))
check("scheme buildable name is AiShouHu.app",
      {e.get("BuildableName") for e in scheme.iter("BuildableReference")} == {"AiShouHu.app"})

# every file reference in pbxproj resolves on disk (ignore products)
src_root = os.path.join(REPO, "ios")
file_refs = re.findall(r"/\* (.*?) \*/ = \{isa = PBXFileReference;[^}]*path = (\"?)(.*?)\2;", pbx)
unresolved = []
for _, _, p in file_refs:
    if p in ("AiShouHu.app", "AiShouHuCore"):
        continue
    if not os.path.exists(os.path.join(src_root, p)):
        # path may be relative to a group; try basename match (file or directory) under ios/
        base = os.path.basename(p)
        found = False
        for root, dirs, files in os.walk(src_root):
            if base in files or base in dirs:
                found = True
                break
        if not found:
            unresolved.append(p)
check("pbxproj file references resolve on disk", not unresolved, str(unresolved))

# every app Swift source under ios/AiShouHu is referenced in pbxproj Sources phase
app_swift = []
for root, _, files in os.walk(os.path.join(IOS, "AiShouHu")):
    for f in files:
        if f.endswith(".swift"):
            app_swift.append(f)
not_in_pbx = [f for f in app_swift if f not in pbx]
check("all app Swift files referenced in pbxproj", not not_in_pbx, str(not_in_pbx))
check("app Swift source count", len(app_swift) == 16, "count=%d" % len(app_swift))

# ---------- 7. xcconfig ----------
base = read(os.path.join(IOS, "Config/Base.xcconfig"))
check("xcconfig PRODUCT_BUNDLE_IDENTIFIER placeholder",
      "PRODUCT_BUNDLE_IDENTIFIER = com.jinyuni.aishouhu" in base)
check("xcconfig MARKETING_VERSION 1.9", "MARKETING_VERSION = 1.9" in base)
check("xcconfig CURRENT_PROJECT_VERSION 10", "CURRENT_PROJECT_VERSION = 10" in base)
check("xcconfig IPHONEOS_DEPLOYMENT_TARGET 14.0",
      "IPHONEOS_DEPLOYMENT_TARGET = 14.0" in base)
check("xcconfig DEVELOPMENT_TEAM empty by default",
      re.search(r"^DEVELOPMENT_TEAM\s*=\s*$", base, re.M) is not None)
check("xcconfig references Info.plist and entitlements",
      "INFOPLIST_FILE = AiShouHu/Resources/Info.plist" in base
      and "CODE_SIGN_ENTITLEMENTS = AiShouHu/Resources/AiShouHu.entitlements" in base)
signing = read(os.path.join(IOS, "Config/Signing.example.xcconfig"))
check("Signing.example contains no real 10-digit team",
      re.search(r"DEVELOPMENT_TEAM = [A-Z0-9]{10}\b", signing) is None or "XXXXXXXXXX" in signing)
check("Signing.example marks placeholder",
      "XXXXXXXXXX" in signing)

# ---------- 8. privacy / tabs / empty state / placeholder readings ----------
app_state = read(os.path.join(IOS, "AiShouHu/App/AppState.swift"))
check("privacy: accept persists then starts permissions",
      "preferences.set(true, forKey: PreferencesKeys.privacyPolicyAccepted)" in app_state
      and "permissionCoordinator.start()" in app_state)
check("privacy: decline does not request permissions",
      "func declinePrivacyPolicy()" in app_state
      and "permissionCoordinator.start()" not in app_state.split("func declinePrivacyPolicy()")[1].split("func ")[0])
consent = read(os.path.join(IOS, "AiShouHu/App/PrivacyConsentView.swift"))
check("consent view has agree + decline + legal links",
      "同意并继续" in consent and "不同意" in consent
      and "LegalDocumentView(document: .privacyPolicy)" in consent
      and "LegalDocumentView(document: .termsOfService)" in consent)
tabs = read(os.path.join(IOS, "AiShouHu/App/MainTabView.swift"))
check("three tabs 首页/设定/我的",
      all(x in tabs for x in ("首页", "设定", "我的")) and tabs.count("tabItem") == 3)
home = read(os.path.join(IOS, "AiShouHu/Features/Home/HomeView.swift"))
# Strip line comments so the "must not display 0 ℃" documentation line is not
# mistaken for a rendered literal.
home_code = "\n".join(re.sub(r"//.*$", "", ln) for ln in home.splitlines())
check("home empty state navigates to SensorListView",
      "SensorListView()" in home and "还没有传感器" in home)
check("home shows -- not 0 ℃/0 %RH",
      'value: "--"' in home_code and "0 ℃" not in home_code and "0 %RH" not in home_code)
theme = read(os.path.join(IOS, "AiShouHu/Features/Components/BrandTheme.swift"))
check("theme: 12pt card radius + brand fonts", "cardRadius: CGFloat = 12" in theme
      and "size: 24" in theme and "size: 18" in theme and "size: 14" in theme and "size: 12" in theme)
dark = 0
for root, _, files in os.walk(os.path.join(IOS, "AiShouHu/Resources/Assets.xcassets")):
    for f in files:
        if f == "Contents.json":
            data = read(os.path.join(root, f))
            if '"appearances"' in data:
                dark += 1
check("color sets include dark-mode variants", dark >= 10, "colorsets_with_appearances=%d" % dark)

# ---------- 9. Core purity ----------
core_forbidden = []
for root, _, files in os.walk(os.path.join(IOS, "Packages/AiShouHuCore/Sources")):
    for f in files:
        if f.endswith(".swift"):
            txt = read(os.path.join(root, f))
            for bad in ("import UIKit", "import CoreBluetooth", "import CocoaMQTT"):
                if bad in txt:
                    core_forbidden.append("%s:%s" % (f, bad))
check("Core has no UIKit/CoreBluetooth/CocoaMQTT imports", not core_forbidden, str(core_forbidden))

# ---------- 10. placeholder tests have assertions ----------
test_files = []
for root, _, files in os.walk(os.path.join(IOS, "Packages/AiShouHuCore/Tests")):
    for f in files:
        if f.endswith(".swift"):
            test_files.append(os.path.join(root, f))
total_assert = sum(read(p).count("XCTAssert") for p in test_files)
func_tests = sum(len(re.findall(r"func test\w+\(", read(p))) for p in test_files)
check("Core tests exist with assertions", test_files and total_assert > 0 and func_tests > 0,
      "files=%d funcs=%d asserts=%d" % (len(test_files), func_tests, total_assert))

# ---------- 11. manifest coverage ----------
manifest = read(os.path.join(REPO, "file_manifest.txt"))
manifest_paths = set()
for line in manifest.splitlines():
    parts = [x.strip() for x in line.split("|")]
    if parts and parts[0]:
        manifest_paths.add(parts[0].rstrip("/"))

def covered(rel):
    rel = rel.replace("\\", "/")
    if rel in manifest_paths:
        return True
    # directory entries
    for mp in manifest_paths:
        if mp.endswith("Assets.xcassets") or mp.endswith("AiShouHuCoreTests"):
            if rel.startswith(mp + "/"):
                # individual file entries also required per implementation claim
                pass
    return rel in manifest_paths

actual_ios = []
for root, _, files in os.walk(IOS):
    for f in files:
        rel = os.path.relpath(os.path.join(root, f), REPO).replace("\\", "/")
        actual_ios.append(rel)
missing_manifest = [r for r in actual_ios if r not in manifest_paths]
check("every ios/ file is listed in file_manifest.txt", not missing_manifest,
      "missing=%d %s" % (len(missing_manifest), missing_manifest[:10]))
# manifest ios paths exist
bad_manifest = []
for mp in manifest_paths:
    if mp.startswith("ios/") or mp.startswith("scripts/ios/"):
        if not os.path.exists(os.path.join(REPO, mp)):
            bad_manifest.append(mp)
check("every manifest ios/ path exists on disk", not bad_manifest, str(bad_manifest))

# ---------- summary ----------
failed = [r for r in results if not r[1]]
print("\nSUMMARY: %d checks, %d passed, %d failed" % (len(results), len(results) - len(failed), len(failed)))
if failed:
    for n, _, d in failed:
        print("  FAILED:", n, d)
    sys.exit(1)
sys.exit(0)
