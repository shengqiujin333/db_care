#!/usr/bin/env python3
"""在已配对的 iPhone 上安装并启动当前 iOS 构建（实现侧签名/安装自检）。

条件（操作者已声明并在脚本中复核）：iPhone 已配对、开发者模式开启、Mac 有可用开发证书与 Team。
凭据/Team 只从环境变量读取，不写入仓库：
    MAC_SSH_PASSWORD=... MAC_DEV_TEAM=M72X5MLWSN python evidence/ios_ble_device_20261202/run_mac_device_smoke.py

步骤：上传 ios/ → 签名构建（-allowProvisioningUpdates）→ devicectl 安装 → 启动 → 确认进程。
不修改 App 数据、不点击界面、不代替测试者的真机验收。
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
BUNDLE = "com.jinyuni.aishouhu"
KEYCHAIN = "/Users/mac/Library/Keychains/login.keychain-db"
SRC = "/tmp/aishouhu_device_20261202/AIP/ios"
DD = "/tmp/aishouhu_device_dd"


def ensure_remote_dir(sftp, remote_dir: str) -> None:
    current = ""
    for part in remote_dir.strip("/").split("/"):
        current += "/" + part
        try:
            sftp.stat(current)
        except IOError:
            sftp.mkdir(current)


def upload_ios(client) -> int:
    sftp = client.open_sftp()
    count = 0
    try:
        ensure_remote_dir(sftp, SRC)
        base = os.path.join(ROOT, "ios")
        for cur, dirs, files in os.walk(base):
            dirs[:] = [d for d in dirs if d not in {".build"}]
            rel = os.path.relpath(cur, base).replace("\\", "/")
            remote_dir = SRC if rel == "." else posixpath.join(SRC, rel)
            ensure_remote_dir(sftp, remote_dir)
            for name in files:
                sftp.put(os.path.join(cur, name), posixpath.join(remote_dir, name))
                count += 1
    finally:
        sftp.close()
    return count


def run(client, command: str, log_name: str, timeout: int = 1800, secret: bool = False):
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
    mode = "w" if not secret else "w"
    with open(os.path.join(EVIDENCE, log_name + ".log"), mode, encoding="utf-8") as handle:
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
    return status, text, err.decode("utf-8", "replace")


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
        print("uploaded:", upload_ios(client))

        run(
            client,
            "xcrun devicectl list devices; echo SEP; security find-identity -v -p codesigning | tail -3",
            "device_readiness",
            180,
        )

        run(
            client,
            "security unlock-keychain -p '" + password + "' '" + KEYCHAIN + "' >/dev/null 2>&1",
            "keychain_unlock",
            120,
            secret=True,
        )

        status, body, err = run(
            client,
            "cd '" + SRC + "' && xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu "
            "-configuration Debug -destination 'generic/platform=iOS' "
            "-derivedDataPath " + DD + " DEVELOPMENT_TEAM=" + TEAM +
            " CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates "
            "OTHER_CODE_SIGN_FLAGS='--keychain " + KEYCHAIN + "' build 2>&1",
            "signed_build",
            2400,
        )
        tail = [line for line in (body + "\n" + err).splitlines() if "BUILD" in line or "error:" in line]
        print("signed build:", tail[-4:])
        failures += 0 if status == 0 else 1

        if status == 0:
            app_path = DD + "/Build/Products/Debug-iphoneos/AiShouHu.app"
            run(
                client,
                "codesign -dv --verify --deep --strict '" + app_path + "' 2>&1 | tail -8; "
                "codesign -d --entitlements :- '" + app_path + "' 2>/dev/null | head -20",
                "signed_app_check",
                300,
            )
            status, body, err = run(
                client,
                "xcrun devicectl device install app --device " + DEVICE + " '" + app_path + "' 2>&1",
                "device_install",
                600,
            )
            failures += 0 if status == 0 else 1

            status, body, err = run(
                client,
                "xcrun devicectl device info apps --device " + DEVICE + " 2>&1",
                "device_apps",
                300,
            )
            installed = BUNDLE in body
            print("installed bundle present:", installed)

            status, body, err = run(
                client,
                "xcrun devicectl device process launch --device " + DEVICE +
                " --terminate-existing " + BUNDLE + " 2>&1",
                "device_launch",
                300,
            )
            failures += 0 if status == 0 else 1
            time.sleep(3)

            status, body, err = run(
                client,
                "xcrun devicectl device info processes --device " + DEVICE + " 2>&1",
                "device_processes",
                300,
            )
            running = "AiShouHu" in body
            print("app process visible:", running)
            failures += 0 if running else 1
    finally:
        client.close()

    print("FAILURES:", failures)
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
