#!/usr/bin/env python3
"""在已授权的 Mac 构建主机上同步 iOS 源码、运行宿主测试并编译 App target。

凭据只从环境变量读取，绝不写入仓库/证据/日志：
    MAC_SSH_PASSWORD=... python evidence/ios_local_data_20261202/run_mac_build_and_tests.py

步骤：
  1. SFTP 上传 `ios/` 到远端临时目录（不删除远端其它文件）；
  2. 逐文件 SHA-256 比较本地与远端，确认编译的是当前源码；
  3. 记录 macOS/Xcode/Swift 版本；
  4. `swift test`（AiShouHuCore，宿主，不含模拟器）；
  5. `xcodebuild -list`；
  6. Debug / generic/platform=iOS / CODE_SIGNING_ALLOWED=NO 编译 App target（不签名、不安装）。

日志写入 evidence/ios_local_data_20261202/mac/<name>.log，并输出汇总。
"""
from __future__ import annotations

import hashlib
import os
import posixpath
import sys
import time
import warnings

warnings.filterwarnings("ignore")
import paramiko

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EVIDENCE = os.path.join(ROOT, "evidence", "ios_local_data_20261202", "mac")
HOST = os.environ.get("MAC_HOST", "192.168.0.100")
USER = os.environ.get("MAC_USER", "mac")
REMOTE = os.environ.get("MAC_REMOTE", "/tmp/aishouhu_localdata_20261202/AIP")
DERIVED = "/tmp/aishouhu_localdata_dd"
# MAC_STEPS=core 只同步 Core 并跑 swift test（快速迭代）；默认 all 跑完整链路。
STEPS = os.environ.get("MAC_STEPS", "all")


def local_files(sub: str):
    base = os.path.join(ROOT, sub)
    for cur, _dirs, files in os.walk(base):
        for name in files:
            path = os.path.join(cur, name)
            rel = os.path.relpath(path, base).replace("\\", "/")
            yield rel, path


def sha256(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def ensure_remote_dir(sftp, remote_dir: str) -> None:
    parts = remote_dir.strip("/").split("/")
    current = ""
    for part in parts:
        current = current + "/" + part
        try:
            sftp.stat(current)
        except IOError:
            sftp.mkdir(current)


def upload(client) -> int:
    sftp = client.open_sftp()
    uploaded = 0
    try:
        ensure_remote_dir(sftp, REMOTE)
        for rel, path in local_files("ios"):
            remote_path = posixpath.join(REMOTE, "ios", rel)
            ensure_remote_dir(sftp, posixpath.dirname(remote_path))
            sftp.put(path, remote_path)
            uploaded += 1
    finally:
        sftp.close()
    return uploaded


def run(client, command: str, log_name: str, timeout: int = 1800):
    started = time.time()
    channel = client.get_transport().open_session()
    channel.settimeout(timeout)
    channel.exec_command(command)
    stdout = b""
    stderr = b""
    while True:
        if channel.recv_ready():
            stdout += channel.recv(65536)
        if channel.recv_stderr_ready():
            stderr += channel.recv_stderr(65536)
        if channel.exit_status_ready() and not channel.recv_ready() and not channel.recv_stderr_ready():
            break
        time.sleep(0.2)
    status = channel.recv_exit_status()
    elapsed = time.time() - started
    body = stdout.decode("utf-8", "replace")
    err = stderr.decode("utf-8", "replace")
    os.makedirs(EVIDENCE, exist_ok=True)
    with open(os.path.join(EVIDENCE, log_name + ".log"), "w", encoding="utf-8") as handle:
        handle.write("$ " + command + "\n")
        handle.write("exit=" + str(status) + " elapsed=" + ("%.1f" % elapsed) + "s\n")
        handle.write("--- stdout ---\n" + body)
        if err.strip():
            handle.write("\n--- stderr ---\n" + err)
    print(f"[{log_name}] exit={status} {elapsed:.1f}s")
    return status, body, err


def main() -> int:
    password = os.environ.get("MAC_SSH_PASSWORD")
    if not password:
        print("MAC_SSH_PASSWORD not set", file=sys.stderr)
        return 2

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(
        HOST,
        username=USER,
        password=password,
        timeout=25,
        banner_timeout=25,
        auth_timeout=25,
        allow_agent=False,
        look_for_keys=False,
    )
    failures = 0
    try:
        print("uploaded files:", upload(client))

        # 远端源码摘要，证明编译/测试对象与工作区一致
        status, body, _ = run(
            client,
            "cd " + REMOTE + " && find ios -name '*.swift' -o -name 'Package.swift' -o -name 'project.pbxproj' "
            "| LC_ALL=C sort | xargs shasum -a 256",
            "remote_source_hashes",
            600,
        )
        failures += 0 if status == 0 else 1
        remote_hashes = {}
        for line in body.splitlines():
            parts = line.split(None, 1)
            if len(parts) == 2:
                remote_hashes[parts[1].strip()] = parts[0]
        local_mismatch = 0
        checked = 0
        for rel, path in local_files("ios"):
            if not (rel.endswith(".swift") or rel in ("Package.swift",)):
                continue
            key = "ios/" + rel
            checked += 1
            if remote_hashes.get(key) != sha256(path):
                local_mismatch += 1
                print("MISMATCH", key)
        pbx = posixpath.join(REMOTE, "ios/AiShouHu.xcodeproj/project.pbxproj")
        status_pbx, body_pbx, _ = run(client, "shasum -a 256 '" + pbx + "'", "remote_pbxproj_hash", 120)
        remote_pbx = body_pbx.split()[0] if body_pbx.strip() else ""
        local_pbx = sha256(os.path.join(ROOT, "ios", "AiShouHu.xcodeproj", "project.pbxproj"))
        print(f"source identity: checked={checked} mismatch={local_mismatch} pbxproj_match={remote_pbx == local_pbx}")
        if local_mismatch or remote_pbx != local_pbx:
            failures += 1

        run(
            client,
            "sw_vers; echo '---'; xcodebuild -version; echo '---'; xcrun --sdk iphoneos --show-sdk-version; "
            "echo '---'; swift --version",
            "mac_environment",
            180,
        )

        status, body, err = run(
            client,
            "cd '" + REMOTE + "/ios/Packages/AiShouHuCore' && swift test 2>&1",
            "swift_test_mac",
            2400,
        )
        print("swift test tail:", (body or err).strip().splitlines()[-1:] if (body or err) else "")
        failures += 0 if status == 0 else 1

        if STEPS == "core":
            print("FAILURES:", failures)
            return 0 if failures == 0 else 1

        # 清空 .build 后重跑，排除缓存掩盖
        status, body, err = run(
            client,
            "cd '" + REMOTE + "/ios/Packages/AiShouHuCore' && swift package clean && swift test 2>&1",
            "swift_test_mac_clean",
            2400,
        )
        print("clean swift test tail:", (body or err).strip().splitlines()[-1:] if (body or err) else "")
        failures += 0 if status == 0 else 1

        run(client, "cd '" + REMOTE + "/ios' && xcodebuild -list -project AiShouHu.xcodeproj 2>&1", "xcodebuild_list", 600)

        status, body, err = run(
            client,
            "cd '" + REMOTE + "/ios' && xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu "
            "-configuration Debug -destination 'generic/platform=iOS' "
            "-derivedDataPath " + DERIVED + " -disableAutomaticPackageResolution "
            "CODE_SIGNING_ALLOWED=NO build 2>&1",
            "xcodebuild_app_debug",
            3600,
        )
        tail = [line for line in (body or err).splitlines() if "BUILD" in line or "error:" in line]
        print("build markers:", tail[-6:])
        failures += 0 if status == 0 else 1

        # 干净重建：删除构建产物但保留已解析的 SPM 检出（避免网络重拉依赖）。
        status, body, err = run(
            client,
            "cd '" + REMOTE + "/ios' && xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu "
            "-configuration Debug -destination 'generic/platform=iOS' "
            "-derivedDataPath " + DERIVED + " -disableAutomaticPackageResolution "
            "CODE_SIGNING_ALLOWED=NO clean build 2>&1",
            "xcodebuild_app_debug_clean",
            3600,
        )
        tail = [line for line in (body or err).splitlines() if "BUILD" in line or "error:" in line]
        print("clean build markers:", tail[-6:])
        failures += 0 if status == 0 else 1

        # 产物身份只读核对（不安装、不签名）
        run(
            client,
            "APP='" + DERIVED + "/Build/Products/Debug-iphoneos/AiShouHu.app'; "
            "test -d \"$APP\" && echo 'product present'; "
            "plutil -p \"$APP/Info.plist\" | grep -E 'CFBundleIdentifier|CFBundleShortVersionString|CFBundleVersion|MinimumOSVersion|UIDeviceFamily' ; "
            "echo '--- codesign ---'; codesign -dv \"$APP\" 2>&1 | head -5; "
            "echo '--- new code symbols ---'; "
            "for BIN in \"$APP/AiShouHu\" \"$APP/AiShouHu.debug.dylib\"; do "
            "  [ -f \"$BIN\" ] || continue; echo \"binary: $BIN\"; "
            "  echo -n 'LocalDataStore symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c LocalDataStore; "
            "  echo -n 'BleGatewayClient symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c BleGatewayClient; "
            "  echo -n 'GatewayCoordinator symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c GatewayCoordinator; "
            "  echo -n 'GatewayReadEvaluator symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c GatewayReadEvaluator; "
            "  echo -n 'AES128ECB symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c AES128ECB; "
            "  echo -n 'FFE0 literal: '; strings -a \"$BIN\" | grep -ci '0000FFE0'; "
            "  echo -n 'FFE2 literal: '; strings -a \"$BIN\" | grep -ci '0000FFE2'; "
            "  echo -n 'MqttCloudClient symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c MqttCloudClient; "
            "  echo -n 'UploadService symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c UploadService; "
            "  echo -n 'ReadingPipeline symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c ReadingPipeline; "
            "  echo -n 'server host literal: '; strings -a \"$BIN\" | grep -c '8.140.23.253'; "
            "  echo -n 'SQLiteStore symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c SQLiteStore; "
            "  echo -n 'DeviceBook symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c DeviceBook; "
            "  echo -n 'macid_name_map literal: '; strings -a \"$BIN\" | grep -c '^macid_name_map$'; "
            "  echo -n 'db file literal: '; strings -a \"$BIN\" | grep -c '^bwtemperature_database1.sqlite$'; "
            "  echo -n 'AlarmController symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c AlarmController; "
            "  echo -n 'AlarmSilenceController symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c AlarmSilenceController; "
            "  echo -n 'AlarmEpisodeTracker symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c AlarmEpisodeTracker; "
            "  echo -n 'WindowTapSilencer symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c WindowTapSilencer; "
            "  echo -n 'ReportCoordinator symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c ReportCoordinator; "
            "  echo -n 'AppDelegate symbols: '; nm -a \"$BIN\" 2>/dev/null | grep -c AppDelegate; "
            "  echo '--- background task ids ---'; plutil -extract BGTaskSchedulerPermittedIdentifiers json -o - \"$APP/Info.plist\"; echo; "
            "  echo '--- background modes ---'; plutil -extract UIBackgroundModes json -o - \"$APP/Info.plist\"; echo; "
            "  echo '--- bundled alarm sound ---'; ls -l \"$APP/alarm.wav\" 2>&1 | head -2; "
            "  echo -n 'alarm.wav bytes: '; wc -c < \"$APP/alarm.wav\" 2>/dev/null; "
            "  echo '--- bundled CA ---'; ls -l \"$APP/jd-ca.crt\" 2>&1 | head -2; "
            "  echo -n 'ca bytes: '; wc -c < \"$APP/jd-ca.crt\" 2>/dev/null; "
            "done",
            "built_app_inspection",
            300,
        )
    finally:
        client.close()

    print("FAILURES:", failures)
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
