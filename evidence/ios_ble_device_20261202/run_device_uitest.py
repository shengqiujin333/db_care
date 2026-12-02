#!/usr/bin/env python3
"""在真实 iPhone 上运行软件测试者已有的扫描状态 UI 用例（只读使用其测试工程）。

目的：实现侧自检真实 CoreBluetooth 可用性与页面观察；不是替代测试者的真机验收。
签名使用操作者已配置的 Team；凭据/Team 仅从环境变量读取，不写入证据。

    MAC_SSH_PASSWORD=... MAC_DEV_TEAM=M72X5MLWSN \
      python evidence/ios_ble_device_20261202/run_device_uitest.py
"""
from __future__ import annotations

import os
import posixpath
import sys
import time
import warnings

warnings.filterwarnings("ignore")
import paramiko

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EVIDENCE = os.path.join(ROOT, "evidence", "ios_ble_device_20261202")
HOST = os.environ.get("MAC_HOST", "192.168.0.100")
USER = os.environ.get("MAC_USER", "mac")
TEAM = os.environ.get("MAC_DEV_TEAM", "M72X5MLWSN")
DEVICE = os.environ.get("MAC_DEVICE_ID", "9933C55E-D770-55AD-8866-A02EFA325B3F")
# Xcode 的 destination id 是硬件 UDID（不是 devicectl 的 CoreDevice UUID）。
DEST = os.environ.get("MAC_DEVICE_DEST", "00008110-001179523E53801E")
KEYCHAIN = "/Users/mac/Library/Keychains/login.keychain-db"
HARNESS_SRC = os.environ.get("HARNESS_DIR", os.path.join(ROOT, "evidence", "ios_ble_verify_20261202", "uitest_harness_tester"))
KEEP_APP_DATA = os.environ.get("KEEP_APP_DATA", "0") == "1"
HARNESS_REMOTE = "/tmp/aishouhu_device_20261202/uitest_harness_tester"
TEST = os.environ.get("UITEST_NAME", "TesterUITests/TesterShellUITests/testGatewayScanUnavailableStateIsVisible")


def ensure_remote_dir(sftp, remote_dir: str) -> None:
    current = ""
    for part in remote_dir.strip("/").split("/"):
        current += "/" + part
        try:
            sftp.stat(current)
        except IOError:
            sftp.mkdir(current)


def upload_tree(client) -> int:
    sftp = client.open_sftp()
    count = 0
    try:
        for cur, dirs, files in os.walk(HARNESS_SRC):
            dirs[:] = [d for d in dirs if d not in {"build", "DerivedData"}]
            rel = os.path.relpath(cur, HARNESS_SRC).replace("\\", "/")
            remote_dir = HARNESS_REMOTE if rel == "." else posixpath.join(HARNESS_REMOTE, rel)
            ensure_remote_dir(sftp, remote_dir)
            for name in files:
                sftp.put(os.path.join(cur, name), posixpath.join(remote_dir, name))
                count += 1
    finally:
        sftp.close()
    return count


def run(client, command: str, log_name: str, timeout: int = 2400, secret: bool = False):
    started = time.time()
    channel = client.get_transport().open_session()
    channel.settimeout(timeout)
    channel.exec_command(command)
    out = b""
    err = b""
    while True:
        if channel.recv_ready():
            out += channel.recv(65536)
        if channel.recv_stderr_ready():
            err += channel.recv_stderr(65536)
        if channel.exit_status_ready() and not channel.recv_ready() and not channel.recv_stderr_ready():
            break
        time.sleep(0.2)
    status = channel.recv_exit_status()
    os.makedirs(EVIDENCE, exist_ok=True)
    text = out.decode("utf-8", "replace")
    with open(os.path.join(EVIDENCE, log_name + ".log"), "w", encoding="utf-8") as handle:
        if secret:
            handle.write("（命令含凭据，未记录）exit=" + str(status) + "\n")
        else:
            handle.write("$ " + command + "\n")
            handle.write("exit=" + str(status) + " elapsed=%.1fs\n" % (time.time() - started))
            handle.write("--- stdout ---\n" + text)
            err_text = err.decode("utf-8", "replace")
            if err_text.strip():
                handle.write("\n--- stderr ---\n" + err_text)
    print(f"[{log_name}] exit={status} {time.time() - started:.1f}s")
    return status, text


def main() -> int:
    password = os.environ.get("MAC_SSH_PASSWORD")
    if not password:
        print("MAC_SSH_PASSWORD not set", file=sys.stderr)
        return 2
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(
        HOST, username=USER, password=password, timeout=25,
        banner_timeout=25, auth_timeout=25, allow_agent=False, look_for_keys=False,
    )
    failures = 0
    try:
        print("uploaded:", upload_tree(client))
        run(
            client,
            "security unlock-keychain -p '" + password + "' '" + KEYCHAIN + "' >/dev/null 2>&1",
            "keychain_unlock",
            120,
            secret=True,
        )

        # 默认重新安装以获得干净隐私状态；KEEP_APP_DATA=1 时保留已保存的网关/设备（冷启动用例需要）。
        if KEEP_APP_DATA:
            run(
                client,
                "xcrun devicectl device install app --device " + DEVICE +
                " '/tmp/aishouhu_device_dd/Build/Products/Debug-iphoneos/AiShouHu.app' 2>&1",
                "device_reinstall_keepdata",
                600,
            )
        else:
            run(
                client,
                "xcrun devicectl device uninstall app --device " + DEVICE + " com.jinyuni.aishouhu 2>&1",
                "device_uninstall",
                300,
            )
            run(
                client,
                "xcrun devicectl device install app --device " + DEVICE +
                " '/tmp/aishouhu_device_dd/Build/Products/Debug-iphoneos/AiShouHu.app' 2>&1",
                "device_reinstall",
                600,
            )

        status, body = run(
            client,
            "cd '" + HARNESS_REMOTE + "' && rm -rf /tmp/ble_device_result.xcresult && "
            "xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests "
            "-configuration Debug -destination 'platform=iOS,id=" + DEST + "' "
            "-derivedDataPath /tmp/ble_device_uitest_dd DEVELOPMENT_TEAM=" + TEAM + " "
            "CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates "
            "CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY='Apple Development' "
            "OTHER_CODE_SIGN_FLAGS='--keychain " + KEYCHAIN + "' "
            "-only-testing:" + TEST + " "
            "-resultBundlePath /tmp/ble_device_result.xcresult 2>&1",
            "device_uitest_scan_state",
            2400,
        )
        failures += 0 if status == 0 else 1
        markers = [line for line in body.splitlines() if "Test Case" in line or "TEST " in line or "error:" in line]
        print("markers:", markers[-8:])
    finally:
        client.close()
    print("FAILURES:", failures)
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
