#!/usr/bin/env python3
"""Independent static configuration checks for the iOS scaffold item.

Scope: files only. This does NOT replace the required Mac build/test evidence.
Run: python evidence/ios_verify_20261202/static_config_check.py
"""
import hashlib
import json
import os
import plistlib
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
checks = []
failures = []


def path(*parts):
    return os.path.join(ROOT, *parts)


def chk(name, ok, detail=""):
    checks.append((name, bool(ok), detail))
    if not ok:
        failures.append(name)


def read_text(*parts):
    with open(path(*parts), "r", encoding="utf-8") as fh:
        return fh.read()


def sha256(*parts):
    h = hashlib.sha256()
    with open(path(*parts), "rb") as fh:
        for block in iter(lambda: fh.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


# --- Info.plist ---
with open(path("ios/AiShouHu/Resources/Info.plist"), "rb") as fh:
    info = plistlib.load(fh)
chk("Info.plist has NSBluetoothAlwaysUsageDescription",
    "NSBluetoothAlwaysUsageDescription" in info)
chk("Info.plist has NSCameraUsageDescription", "NSCameraUsageDescription" in info)
chk("UIBackgroundModes complete",
    set(["bluetooth-central", "audio", "fetch", "processing"]).issubset(
        set(info.get("UIBackgroundModes", []))),
    str(info.get("UIBackgroundModes")))
bg_ids = info.get("BGTaskSchedulerPermittedIdentifiers", [])
chk("BGTaskSchedulerPermittedIdentifiers 2 entries derived from bundle id",
    len(bg_ids) == 2 and all("$(PRODUCT_BUNDLE_IDENTIFIER)" in x for x in bg_ids),
    str(bg_ids))
ats = info.get("NSAppTransportSecurity", {})
chk("NSAllowsArbitraryLoads=true", ats.get("NSAllowsArbitraryLoads") is True)
forbidden = [
    "NSLocationAlwaysUsageDescription",
    "NSLocationWhenInUseUsageDescription",
    "NSLocationAlwaysAndWhenInUseUsageDescription",
    "NSHealthShareUsageDescription",
    "NSHealthUpdateUsageDescription",
    "NSMicrophoneUsageDescription",
    "NSContactsUsageDescription",
    "NSMotionUsageDescription",
]
present_forbidden = [k for k in forbidden if k in info]
chk("no location/health/microphone/contacts keys", not present_forbidden,
    str(present_forbidden))
chk("portrait only", info.get("UISupportedInterfaceOrientations") == [
    "UIInterfaceOrientationPortrait"], str(info.get("UISupportedInterfaceOrientations")))

# --- entitlements ---
with open(path("ios/AiShouHu/Resources/AiShouHu.entitlements"), "rb") as fh:
    ent = plistlib.load(fh)
chk("entitlements empty dict", ent == {}, repr(ent))

# --- Package.swift ---
pkg = read_text("ios/Packages/AiShouHuCore/Package.swift")
chk("Package.swift iOS 14", ".iOS(.v14)" in pkg)
chk("Package.swift macOS 11", ".macOS(.v11)" in pkg)
chk("Package.swift no external dependencies", "dependencies: []" in pkg)

# --- Package.resolved ---
resolved = json.loads(read_text(
    "ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"))
pins = {p["identity"]: p for p in resolved.get("pins", [])}
chk("exactly three SPM pins", len(pins) == 3, str(sorted(pins)))
expected_pins = {
    "cocoamqtt": ("2.4.2", "236ff0621ad93504ad2419222636a3340d6b6c7a"),
    "starscream": ("4.0.8", "c6bfd1af48efcc9a9ad203665db12375ba6b145a"),
    "mqttcocoaasyncsocket": ("1.0.8", "ce3e18607fd01079495f86ff6195d8a3ca469f73"),
}
for identity, (version, revision) in expected_pins.items():
    state = pins.get(identity, {}).get("state", {})
    chk("pin %s == %s" % (identity, version),
        state.get("version") == version and state.get("revision") == revision,
        "%s/%s" % (state.get("version"), state.get("revision")))

# --- Base.xcconfig ---
xc = read_text("ios/Config/Base.xcconfig")
for key, value in [
    ("IPHONEOS_DEPLOYMENT_TARGET", "14.0"),
    ("PRODUCT_BUNDLE_IDENTIFIER", "com.jinyuni.aishouhu"),
    ("MARKETING_VERSION", "1.9"),
    ("CURRENT_PROJECT_VERSION", "10"),
    ("SWIFT_VERSION", "5.0"),
]:
    chk("Base.xcconfig %s=%s" % (key, value),
        re.search(r"^%s\s*=\s*%s\s*$" % (re.escape(key), re.escape(value)),
                  xc, re.M) is not None)
chk("Base.xcconfig DEVELOPMENT_TEAM empty",
    re.search(r"^DEVELOPMENT_TEAM\s*=\s*$", xc, re.M) is not None)
chk("Base.xcconfig INFOPLIST_FILE/entitlements paths",
    "INFOPLIST_FILE = AiShouHu/Resources/Info.plist" in xc
    and "CODE_SIGN_ENTITLEMENTS = AiShouHu/Resources/AiShouHu.entitlements" in xc)

# --- Signing example contains placeholder only ---
signing = read_text("ios/Config/Signing.example.xcconfig")
chk("Signing example uses placeholder Team",
    "DEVELOPMENT_TEAM = XXXXXXXXXX" in signing)
chk("Signing example carries no private key/password markers",
    not re.search(r"(?i)(BEGIN [A-Z ]*PRIVATE KEY|password\s*=|passphrase\s*=)", signing))

# --- LegalDocumentView D01 fix ---
legal = read_text("ios/AiShouHu/Features/Legal/LegalDocumentView.swift")
chk("D01 fix uses $loadFailed projection", "let binding = $loadFailed" in legal)
chk("D01 old broken form absent", "let binding = loadFailed" not in legal)
chk("Coordinator stores Binding<Bool>",
    "private let loadFailed: Binding<Bool>" in legal)

# --- pbxproj wiring ---
pbx = read_text("ios/AiShouHu.xcodeproj/project.pbxproj")
chk("pbxproj objectVersion 56", "objectVersion = 56;" in pbx)
chk("pbxproj references Base.xcconfig", "Base.xcconfig" in pbx)
chk("pbxproj declares local AiShouHuCore package",
    'XCLocalSwiftPackageReference "Packages/AiShouHuCore"' in pbx)
chk("pbxproj declares remote CocoaMQTT package",
    'XCRemoteSwiftPackageReference "CocoaMQTT"' in pbx)
chk("pbxproj single app target AiShouHu",
    'PBXNativeTarget "AiShouHu"' in pbx)

# --- schemes ---
chk("shared scheme AiShouHu exists",
    os.path.isfile(path(
        "ios/AiShouHu.xcodeproj/xcshareddata/xcschemes/AiShouHu.xcscheme")))

# --- source identity vs Mac build record ---
mac_hashes = {
    "LegalDocumentView.swift": "b7bb9dfd0e94ac5d8247f8cedc5639546330345187e0d9e0bb3deacfdaff9891",
    "project.pbxproj": "25375e755cb626b5211813f61747911b98c98faaa3a38626c364998feda986cc",
    "Info.plist": "b5ebaf68e9c39be677e5e1236a5fc0e0853c45fe72ba248355db2f0258296510",
    "Package.swift": "fe325ddd42c511d3ee7fbb08ee1f2d03bad3d4ba6edad424e6e2d25498185aa2",
    "Package.resolved": "e66f19c263626f12cbf01b1256bd2b01f30a40ddcb7661999d2f69b001f1fab4",
    "Base.xcconfig": "1373441e1a66f26e3be07c6ac0f76ca21a816b308ca2b05255b1e2425542801a",
    "AiShouHu.entitlements": "b5ffd45f294d9fddfd3ed528d32439939a18e4ce68a4ea36bf8929aeec9bdbee",
}
hash_paths = {
    "LegalDocumentView.swift": ("ios/AiShouHu/Features/Legal/LegalDocumentView.swift",),
    "project.pbxproj": ("ios/AiShouHu.xcodeproj/project.pbxproj",),
    "Info.plist": ("ios/AiShouHu/Resources/Info.plist",),
    "Package.swift": ("ios/Packages/AiShouHuCore/Package.swift",),
    "Package.resolved": ("ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",),
    "Base.xcconfig": ("ios/Config/Base.xcconfig",),
    "AiShouHu.entitlements": ("ios/AiShouHu/Resources/AiShouHu.entitlements",),
}
for name, expected in mac_hashes.items():
    actual = sha256(*hash_paths[name])
    chk("local %s matches 2026-12-02 Mac build source hash" % name,
        actual == expected, actual)

# --- manifest coverage for ios/ and this evidence dir ---
manifest_path = path("file_manifest.txt")
manifest_paths = set()
with open(manifest_path, "r", encoding="utf-8", errors="replace") as fh:
    for line in fh:
        parts = [x.strip() for x in line.split("|")]
        if parts and parts[0]:
            manifest_paths.add(parts[0].replace("\\", "/"))

disk_ios = []
for base, _dirs, files in os.walk(path("ios")):
    for f in files:
        rel = os.path.relpath(os.path.join(base, f), ROOT).replace("\\", "/")
        disk_ios.append(rel)
missing_in_manifest = [f for f in disk_ios if f not in manifest_paths]
chk("all ios/ files present in file_manifest.txt",
    not missing_in_manifest, str(missing_in_manifest[:10]))

manifest_ios = [m for m in manifest_paths
                if m.startswith("ios/") or m.startswith("evidence/ios_scaffold_recheck_20261202/")
                or m.startswith("evidence/ios_verify_20261202/")]
missing_on_disk = [m for m in manifest_ios
                   if not os.path.exists(os.path.join(ROOT, m))]
chk("manifest ios/evidence paths exist on disk", not missing_on_disk,
    str(missing_on_disk[:10]))

# --- summary ---
print("iOS scaffold independent static configuration checks")
print("root:", ROOT)
for name, ok, detail in checks:
    print(("PASS " if ok else "FAIL ") + name + ((" :: " + detail) if detail and not ok else ""))
print("SUMMARY: %d checks, %d passed, %d failed" %
      (len(checks), len(checks) - len(failures), len(failures)))
sys.exit(0 if not failures else 1)
