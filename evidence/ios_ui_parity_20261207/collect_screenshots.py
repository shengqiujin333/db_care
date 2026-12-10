#!/usr/bin/env python3
"""Export XCUITest screenshot attachments from Mac result bundles to evidence."""
from __future__ import annotations

import os
import posixpath
import sys
import warnings

warnings.filterwarnings("ignore")
import paramiko

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HOST = os.environ.get("MAC_HOST", "192.168.0.100")
USER = os.environ.get("MAC_USER", "mac")
EVIDENCE = os.path.join(ROOT, "evidence", "ios_ui_parity_20261207", "screenshots")


def ensure_local(path: str) -> None:
    os.makedirs(path, exist_ok=True)


def download_tree(sftp, remote_root: str, local_root: str) -> int:
    count = 0
    for entry in sftp.listdir_attr(remote_root):
        remote = posixpath.join(remote_root, entry.filename)
        local = os.path.join(local_root, entry.filename)
        if entry.st_mode & 0o040000:
            ensure_local(local)
            count += download_tree(sftp, remote, local)
        else:
            if entry.filename.lower().endswith((".png", ".jpg", ".jpeg", ".json")):
                sftp.get(remote, local)
                count += 1
    return count


def main() -> int:
    password = os.environ.get("MAC_SSH_PASSWORD")
    if not password:
        print("MAC_SSH_PASSWORD not set", file=sys.stderr)
        return 2
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(HOST, username=USER, password=password, timeout=25, allow_agent=False, look_for_keys=False)
    try:
        ensure_local(EVIDENCE)
        jobs = [
            ("/tmp/ble_device_result.xcresult", "device"),
            ("/tmp/ble_uitest_result.xcresult", "simulator"),
        ]
        for remote_bundle, label in jobs:
            out_dir = "/tmp/ui_shots_" + label
            command = (
                "rm -rf '" + out_dir + "'; mkdir -p '" + out_dir + "'; "
                "xcrun xcresulttool export attachments --path '" + remote_bundle + "' "
                "--output-path '" + out_dir + "' 2>&1 | tail -3"
            )
            _, stdout, stderr = client.exec_command(command, timeout=300)
            print(label, stdout.read().decode("utf-8", "replace").strip())
            print(label, stderr.read().decode("utf-8", "replace").strip())
            sftp = client.open_sftp()
            try:
                target = os.path.join(EVIDENCE, label)
                ensure_local(target)
                count = download_tree(sftp, out_dir, target)
                print(label, "downloaded", count)
            finally:
                sftp.close()
    finally:
        client.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
