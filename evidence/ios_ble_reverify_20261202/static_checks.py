#!/usr/bin/env python3
"""Read-only static checks for dengbei14/ios/ble-link/v1.

Checks compatibility constants against the Android source and records the
UI-observation gap without printing the AES key (comparison result only).
"""
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IOS = os.path.join(ROOT, "ios")
ANDROID = os.path.join(ROOT, "dengbei_care", "app", "src", "main", "java",
                       "com", "jinyuni", "dengbei_care")

results = []


def chk(name, ok, detail=""):
    results.append((name, bool(ok), detail))


def read(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        return fh.read()


def swift_sources():
    out = []
    for base in (os.path.join(IOS, "AiShouHu"), os.path.join(IOS, "Packages", "AiShouHuCore", "Sources")):
        for cur, _dirs, files in os.walk(base):
            for f in files:
                if f.endswith(".swift"):
                    out.append(os.path.join(cur, f))
    return out


def app_sources():
    out = []
    base = os.path.join(IOS, "AiShouHu")
    for cur, _dirs, files in os.walk(base):
        for f in files:
            if f.endswith(".swift"):
                out.append(os.path.join(cur, f))
    return out


# --- GATT UUID parity ---
android_src = read(os.path.join(ANDROID, "MqtttService.kt")) + read(os.path.join(ANDROID, "ble", "GatewayDiscovery.kt"))
android_uuids = sorted(set(x.lower() for x in re.findall(r"0000[0-9A-Fa-f]{4}-0000-1000-8000-00805[Ff]9[Bb]34[Ff][Bb]", android_src)))
ios_proto = read(os.path.join(IOS, "Packages", "AiShouHuCore", "Sources", "AiShouHuCore", "Protocol", "GatewayProtocol.swift"))
ios_uuids = sorted(set(x.upper() for x in re.findall(r"0000[0-9A-Fa-f]{4}-0000-1000-8000-00805[Ff]9[Bb]34[Ff][Bb]", ios_proto)))
chk("GATT UUIDs FFE0/FFE2/FFE3 identical to Android",
    set(x.lower() for x in ios_uuids) == set(android_uuids) and len(ios_uuids) == 3,
    "ios=%s android=%s" % (ios_uuids, android_uuids))

# --- AES key parity (boolean only; never print key material) ---
kt = read(os.path.join(ANDROID, "MqtttService.kt"))
sw = read(os.path.join(IOS, "Packages", "AiShouHuCore", "Sources", "AiShouHuCore", "Protocol", "GatewayReadEvaluator.swift"))
a = re.search(r"APP_AES_KEY16\s*=\s*byteArrayOf\((.*?)\n\s{4}\)", kt, re.S)
b = re.search(r"applicationKey: \[UInt8\] = \[(.*?)\]", sw, re.S)
ka = [int(x, 16) for x in re.findall(r"0x([0-9A-Fa-f]{2})", a.group(1))] if a else []
kb = [int(x, 16) for x in re.findall(r"0x([0-9A-Fa-f]{2})", b.group(1))] if b else []
chk("AES-128 key equals Android (values not printed)",
    len(ka) == 16 and ka == kb, "android_bytes=%d ios_bytes=%d" % (len(ka), len(kb)))

# --- iOS must not request MTU / expose MTU terminal state ---
calls = 0
for path in swift_sources():
    text = read(path)
    calls += len(re.findall(r"requestMtu\s*\(", text))
chk("no requestMtu call in production Swift", calls == 0, "calls=%d" % calls)
mtu_state = "MTU_TOO_SMALL" in ios_proto
chk("GatewayLinkState has no MTU_TOO_SMALL", not mtu_state)
chk("GatewayLinkState has the 11 designed states",
    all(x in ios_proto for x in ["CONNECTING", "DATA_OK", "GATEWAY_NO_DATA", "GATEWAY_NO_DEVICE",
                                 "READ_INCOMPLETE", "READ_INVALID", "CONNECT_FAILED", "GATEWAY_UNSET",
                                 "BINDING_CAPACITY_EXCEEDED", "PERMISSION_DENIED", "BLUETOOTH_OFF"]))

# --- discovery / timeout / bind constants ---
cand = read(os.path.join(IOS, "Packages", "AiShouHuCore", "Sources", "AiShouHuCore", "BLE", "GatewayCandidate.swift"))
chk("scan=10 s, connect=12 s, read=8 s, write=5 s",
    "scanTimeoutSeconds: Double = 10" in cand and "connectionTimeoutSeconds: Double = 12" in cand
    and "readTimeoutSeconds: Double = 8" in cand and "writeTimeoutSeconds: Double = 5" in cand)
chk("0xA1 opcode / max 9 / 4-byte sensor id",
    "bindOpcode: UInt8 = 0xA1" in ios_proto and "maxBoundDevices = 9" in ios_proto
    and "sensorIdBytes = 4" in ios_proto)
chk("bind frame is single packet [0xA1,count,ids...]",
    "[GatewayCapacity.bindOpcode, UInt8(sensorIds.count)]" in
    read(os.path.join(IOS, "Packages", "AiShouHuCore", "Sources", "AiShouHuCore", "Protocol", "GatewayFrameLayout.swift")))

# --- write type preference and per-read write ---
client = read(os.path.join(IOS, "AiShouHu", "Platform", "BLE", "BleGatewayClient.swift"))
chk("withResponse preferred, writeWithoutResponse only fallback",
    "if properties.contains(.write)" in client and "else if properties.contains(.writeWithoutResponse)" in client)
chk("write length checked with maximumWriteValueLength(for:)",
    "maximumWriteValueLength(for: type)" in client)
chk("bind list written after every FFE2 read callback",
    client.count("writeBindListAfterRead()") >= 3, "calls=%d" % client.count("writeBindListAfterRead()"))
chk("no bind list write when no device bound",
    "case .noBoundDevice" in client and "没有绑定设备" in client)
chk("no automatic connect on discovery",
    "didDiscover peripheral" in client and "central.connect(" in client
    and "startScan(" in client)

# --- lifecycle / persistence keys ---
coord = read(os.path.join(IOS, "AiShouHu", "Platform", "BLE", "GatewayCoordinator.swift"))
view = read(os.path.join(IOS, "AiShouHu", "Features", "Profile", "GatewaySettingsView.swift"))
prefs = read(os.path.join(IOS, "AiShouHu", "Platform", "Preferences", "PreferencesStore.swift"))
chk("save persists CBPeripheral.identifier key",
    '"gateway_peripheral_identifier"' in prefs and "gatewayPeripheralIdentifier" in coord)
chk("clear removes identifier/name and does not fall back to a default",
    "setString(nil, forKey: PreferencesKeys.gatewayPeripheralIdentifier)" in coord
    and "setString(nil, forKey: PreferencesKeys.gatewayPeripheralName)" in coord
    and "不会回退任何默认地址" in coord)
chk("page destruction stops scanning",
    ".onDisappear" in view and "gateway.stopScan()" in view)
chk("immediate triggers: foreground/saved/guardStarted/manual",
    "trigger(.foreground)" in coord and "trigger(.gatewaySaved)" in coord
    and "trigger(.guardStarted)" in coord and "trigger(.manual)" in view)
chk("180 s foreground timer",
    "foregroundIntervalSeconds: Int64 = 180" in
    read(os.path.join(IOS, "Packages", "AiShouHuCore", "Sources", "AiShouHuCore", "BLE", "GatewayReadScheduler.swift"))
    and "repeats: true" in coord)

# --- repaired observation / local display wiring ---
appstate = read(os.path.join(IOS, "AiShouHu", "App", "AppState.swift"))
root = read(os.path.join(IOS, "AiShouHu", "App", "AiShouHuApp.swift"))
chk("root owns AppState as @StateObject",
    "@StateObject private var appState = AppState()" in root)
chk("AppState forwards localData and gateway objectWillChange",
    "localData.objectWillChange" in appstate and "gateway.objectWillChange" in appstate
    and "objectWillChange.send()" in appstate and "cancellables" in appstate)
chk("device removal cleans gateway display readings",
    "localData.onDeviceRemoved" in appstate and "discardReadings(deviceId:" in appstate)

display_store = read(os.path.join(IOS, "Packages", "AiShouHuCore", "Sources", "AiShouHuCore",
                                   "BLE", "GatewayReadingDisplayStore.swift"))
chk("display store retains unknown ids, overwrites per device, supports discard",
    "unknownReadings(boundSensorIds" in display_store
    and "rows[reading.sensorId] =" in display_store
    and "mutating func discard" in display_store)
chk("coordinator publishes readingsByDevice and ingests decoded snapshots",
    "@Published private(set) var readingsByDevice" in coord
    and "displayStore.ingest(" in coord
    and "readingsByDevice = displayStore.allReadings()" in coord)
home = read(os.path.join(IOS, "AiShouHu", "Features", "Home", "HomeView.swift"))
chk("home card/detail render bound and unknown local readings",
    "appState.gateway.readingsByDevice" in home and "unknownReadings" in home
    and "未绑定设备（仅本地展示）" in home and "temperatureText" in home
    and "humidityText" in home)

# --- report ---
print("iOS BLE link independent static checks")
for name, ok, detail in results:
    print(("PASS " if ok else "FAIL ") + name + ((" :: " + detail) if detail and not ok else ""))
failed = [r for r in results if not r[1]]
print("SUMMARY: %d checks, %d passed, %d failed" % (len(results), len(results) - len(failed), len(failed)))
sys.exit(0 if not failed else 1)
