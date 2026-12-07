#!/usr/bin/env python3
"""Run the independent alarm verification package against the current Core on Mac.

Uploads the current `ios/` tree and the tester's independent package to a temp
directory, then runs `swift test` there. Credentials only from MAC_SSH_PASSWORD.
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
EVIDENCE = os.path.join(ROOT, "evidence", "ios_alarm_silence_20261203")
HOST = os.environ.get("MAC_HOST", "192.168.0.100")
USER = os.environ.get("MAC_USER", "mac")
BASE = "/tmp/aishouhu_alarm_independent"
SRC = BASE + "/ios"
INDEP = BASE + "/evidence/ios_alarm_verify_20261204/independent_tests"
LOCAL_INDEP = os.path.join(ROOT, "evidence", "ios_alarm_verify_20261204", "independent_tests")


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
        dirs[:] = [d for d in dirs if d not in {".build", "DerivedData", ".git"}]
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
    body = (out + err).decode("utf-8", "replace")
    exit_code = channel.recv_exit_status()
    os.makedirs(EVIDENCE, exist_ok=True)
    with open(os.path.join(EVIDENCE, log_name + ".log"), "w", encoding="utf-8") as handle:
        handle.write(body)
    print(f"[{log_name}] exit={exit_code} {time.time() - started:.1f}s")
    return exit_code, body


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
            uploaded += upload_tree(sftp, LOCAL_INDEP, INDEP)
        finally:
            sftp.close()
        print("uploaded:", uploaded)
        status, body = run(
            client,
            "cd '" + INDEP + "' && swift package clean && swift test 2>&1",
            "independent_alarm_tests_after_d1_d5",
            2400,
        )
        failures += 0 if status == 0 else 1
        tail = [line for line in body.splitlines() if "Test Suite" in line or "Executed" in line or "error:" in line]
        print("tail:", tail[-6:])
    finally:
        client.close()
    print("FAILURES:", failures)
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
