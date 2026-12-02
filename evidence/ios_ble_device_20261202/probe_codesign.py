#!/usr/bin/env python3
"""Mac 登录钥匙串解锁与 codesign 可用性探测（不记录口令）。

用法：MAC_SSH_PASSWORD=... python evidence/ios_ble_device_20261202/probe_codesign.py
输出只包含命令退出码与错误摘要；口令不写入 stdout/证据/日志。
"""
from __future__ import annotations

import os
import warnings

warnings.filterwarnings("ignore")
import paramiko

HOST = os.environ.get("MAC_HOST", "192.168.0.100")
USER = os.environ.get("MAC_USER", "mac")
IDENTITY = os.environ.get("MAC_SIGN_IDENTITY", "6BA89BA6081639BBC3A3B73D5E2BD02D4DAF3AAD")
KEYCHAIN = "/Users/mac/Library/Keychains/login.keychain-db"


def main() -> int:
    password = os.environ.get("MAC_SSH_PASSWORD")
    if not password:
        print("MAC_SSH_PASSWORD not set")
        return 2
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(
        HOST, username=USER, password=password, timeout=25,
        banner_timeout=25, auth_timeout=25, allow_agent=False, look_for_keys=False,
    )

    def run(command: str, label: str, secret: bool = False) -> int:
        _stdin, stdout, stderr = client.exec_command(command)
        out = stdout.read().decode("utf-8", "replace")
        err = stderr.read().decode("utf-8", "replace")
        status = stdout.channel.recv_exit_status()
        print("##", label, "exit", status)
        if not secret:
            summary = (out + err).strip().splitlines()
            for line in summary[-6:]:
                print("   ", line[:200])
        return status

    try:
        run("security show-keychain-info '" + KEYCHAIN + "' 2>&1", "keychain-info-before")
        run(
            "security unlock-keychain -p '" + password + "' '" + KEYCHAIN + "' >/dev/null 2>&1",
            "unlock",
            secret=True,
        )
        run("security show-keychain-info '" + KEYCHAIN + "' 2>&1", "keychain-info-after")
        run(
            "rm -f /tmp/cs_probe.txt; echo probe > /tmp/cs_probe.txt; "
            "/usr/bin/codesign --force --sign " + IDENTITY + " --timestamp=none /tmp/cs_probe.txt 2>&1",
            "codesign-probe",
        )
    finally:
        client.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
