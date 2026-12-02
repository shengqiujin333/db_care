#!/usr/bin/env python3
"""在 Mac 模拟器上复跑软件测试者已有的 BLE 扫描状态 UI 用例（只读使用其测试工程）。

用途：修复 `D1（视图未观察 GatewayCoordinator）` 后的自测。只上传/构建/安装/运行，
不修改 `evidence/ios_ble_verify_20261202/uitest_harness_tester` 的测试代码。

凭据只从环境变量读取：
    MAC_SSH_PASSWORD=... python evidence/ios_local_data_20261202/run_ble_uitest.py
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
EVIDENCE = os.path.join(ROOT, "evidence", "ios_local_data_20261202", "mac_uitest")
HOST = os.environ.get("MAC_HOST", "192.168.0.100")
USER = os.environ.get("MAC_USER", "mac")
SRC = "/tmp/aishouhu_localdata_20261202/AIP/ios"
HARNESS = "/tmp/aishouhu_localdata_20261202/ble_uitest_harness"
DD = "/tmp/aishouhu_localdata_dd"
DEVICE = "99E3934E-56AC-4B55-B468-EAD0E9ED2DA7"
TEST = os.environ.get("UITEST_NAME", "TesterUITests/TesterShellUITests/testGatewayScanUnavailableStateIsVisible")
HARNESS_SRC_DIR = os.environ.get("HARNESS_DIR", os.path.join(ROOT, "evidence", "ios_ble_verify_20261202", "uitest_harness_tester"))


def ensure_remote_dir(sftp, remote_dir: str) -> None:
    parts = remote_dir.strip("/").split("/")
    current = ""
    for part in parts:
        current += "/" + part
        try:
            sftp.stat(current)
        except IOError:
            sftp.mkdir(current)


def upload_tree(sftp, local_root: str, remote_root: str) -> int:
    count = 0
    for cur, dirs, files in os.walk(local_root):
        dirs[:] = [d for d in dirs if d not in {".build", "DerivedData"}]
        rel = os.path.relpath(cur, local_root).replace("\\", "/")
        remote_dir = remote_root if rel == "." else posixpath.join(remote_root, rel)
        ensure_remote_dir(sftp, remote_dir)
        for name in files:
            sftp.put(os.path.join(cur, name), posixpath.join(remote_dir, name))
            count += 1
    return count


def run(client, command: str, log_name: str, timeout: int = 2400):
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
    with open(os.path.join(EVIDENCE, log_name + ".log"), "w", encoding="utf-8") as handle:
        handle.write("$ " + command + "\n")
        handle.write("exit=" + str(status) + " elapsed=%.1fs\n" % (time.time() - started))
        handle.write("--- stdout ---\n" + out.decode("utf-8", "replace"))
        if err.strip():
            handle.write("\n--- stderr ---\n" + err.decode("utf-8", "replace"))
    print(f"[{log_name}] exit={status} {time.time() - started:.1f}s")
    return status, out.decode("utf-8", "replace")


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
        sftp = client.open_sftp()
        try:
            uploaded = upload_tree(sftp, os.path.join(ROOT, "ios"), SRC)
            uploaded += upload_tree(
                sftp,
                HARNESS_SRC_DIR,
                HARNESS,
            )
        finally:
            sftp.close()
        print("uploaded:", uploaded)

        run(client, "xcrun simctl list devices", "simctl_devices", 120)

        status, _ = run(
            client,
            "cd '" + SRC + "' && xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu "
            "-configuration Debug -destination 'platform=iOS Simulator,id=" + DEVICE + "' "
            "-derivedDataPath " + DD + " -disableAutomaticPackageResolution "
            "CODE_SIGNING_ALLOWED=NO build 2>&1",
            "simulator_build",
            2400,
        )
        failures += 0 if status == 0 else 1

        run(client, "xcrun simctl bootstatus " + DEVICE + " -b", "simulator_boot", 600)
        run(client, "xcrun simctl uninstall " + DEVICE + " com.jinyuni.aishouhu", "simulator_uninstall", 120)
        status, _ = run(
            client,
            "xcrun simctl install " + DEVICE + " '" + DD + "/Build/Products/Debug-iphonesimulator/AiShouHu.app'",
            "simulator_install",
            300,
        )
        failures += 0 if status == 0 else 1

        status, body = run(
            client,
            "rm -rf /tmp/ble_uitest_result.xcresult; cd '" + HARNESS + "' && xcodebuild test -project TesterUITests.xcodeproj "
            "-scheme TesterUITests -configuration Debug "
            "-destination 'platform=iOS Simulator,id=" + DEVICE + "' "
            "-derivedDataPath /tmp/lv_uitest_dd CODE_SIGNING_ALLOWED=NO "
            "-only-testing:" + TEST + " "
            "-resultBundlePath /tmp/ble_uitest_result.xcresult 2>&1",
            "uitest_scan_state",
            2400,
        )
        failures += 0 if status == 0 else 1
        tail = [line for line in body.splitlines() if "Test Case" in line or "TEST" in line]
        print("uitest markers:", tail[-6:])
    finally:
        client.close()

    print("FAILURES:", failures)
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
