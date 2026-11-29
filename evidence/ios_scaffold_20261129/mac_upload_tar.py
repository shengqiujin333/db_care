#!/usr/bin/env python3
"""Upload a local tar.gz to the authorized Mac and extract it under a target dir.

Usage:
  MAC_SSH_PASSWORD=... python mac_upload_tar.py <local.tar.gz> <remote_dir>

The archive is extracted with `tar -xzf` inside <remote_dir>. Nothing is
deleted on the remote side; this only adds/overwrites the synced tree.
"""
import os
import sys

import paramiko

HOST = os.environ.get("MAC_HOST", "192.168.0.103")
USER = os.environ.get("MAC_USER", "mac")


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    local_tar, remote_dir = sys.argv[1], sys.argv[2]
    password = os.environ.get("MAC_SSH_PASSWORD")
    key_path = os.environ.get("MAC_SSH_KEY")
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    kwargs = {"hostname": HOST, "username": USER, "timeout": 15, "banner_timeout": 15}
    if key_path:
        kwargs["key_filename"] = key_path
    elif password:
        kwargs["password"] = password
        kwargs["allow_agent"] = False
        kwargs["look_for_keys"] = False
    else:
        print("no SSH credential in environment", file=sys.stderr)
        return 2
    client.connect(**kwargs)
    try:
        sftp = client.open_sftp()
        remote_tar = "/tmp/aishouhu_ios_sync.tar.gz"
        sftp.put(local_tar, remote_tar)
        sftp.close()
        cmd = f"mkdir -p {remote_dir!r} && tar -C {remote_dir!r} -xzf {remote_tar} && rm -f {remote_tar} && echo EXTRACT_OK"
        stdin, stdout, stderr = client.exec_command(cmd, timeout=120)
        stdin.close()
        out = stdout.read().decode("utf-8", "replace")
        err = stderr.read().decode("utf-8", "replace")
        rc = stdout.channel.recv_exit_status()
        sys.stdout.write(out)
        if err:
            sys.stderr.write(err)
        print(f"[remote exit code: {rc}]")
        return rc
    finally:
        client.close()


if __name__ == "__main__":
    sys.exit(main())
