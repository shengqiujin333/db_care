#!/usr/bin/env python3
"""Bounded SSH runner for the authorized Mac host.

Password is read from the environment variable MAC_SSH_PASSWORD (never from a
file and never printed). Optional key auth via MAC_SSH_KEY.

Usage:
  MAC_SSH_PASSWORD=... python mac_ssh_run.py [--timeout 300] -- "command"

Exit code is the remote command's exit status (255 on transport failure).
"""
import argparse
import os
import sys

import paramiko

DEFAULT_HOST = os.environ.get("MAC_HOST", "192.168.0.103")
DEFAULT_USER = os.environ.get("MAC_USER", "mac")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default=DEFAULT_HOST)
    ap.add_argument("--user", default=DEFAULT_USER)
    ap.add_argument("--timeout", type=int, default=120)
    ap.add_argument("command", nargs=argparse.REMAINDER)
    args = ap.parse_args()

    cmd = " ".join(args.command).lstrip()
    if cmd.startswith("--"):
        cmd = cmd[2:].lstrip()
    if not cmd:
        print("no remote command given", file=sys.stderr)
        return 2

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    connect_kwargs = {
        "hostname": args.host,
        "username": args.user,
        "timeout": 15,
        "banner_timeout": 15,
        "auth_timeout": 20,
    }
    key_path = os.environ.get("MAC_SSH_KEY")
    password = os.environ.get("MAC_SSH_PASSWORD")
    if key_path:
        connect_kwargs["key_filename"] = key_path
        if password:
            connect_kwargs["passphrase"] = password
    elif password:
        connect_kwargs["password"] = password
        connect_kwargs["allow_agent"] = False
        connect_kwargs["look_for_keys"] = False
    else:
        print("no SSH credential in environment", file=sys.stderr)
        return 2

    try:
        client.connect(**connect_kwargs)
    except Exception as exc:  # noqa: BLE001 - report transport failure verbatim
        print(f"SSH_CONNECT_FAILED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 255

    try:
        stdin, stdout, stderr = client.exec_command(cmd, timeout=args.timeout)
        stdin.close()
        out = stdout.read().decode("utf-8", "replace")
        err = stderr.read().decode("utf-8", "replace")
        rc = stdout.channel.recv_exit_status()
        sys.stdout.write(out)
        if err:
            sys.stderr.write(err)
        print(f"\n[remote exit code: {rc}]")
        return rc
    finally:
        client.close()


if __name__ == "__main__":
    sys.exit(main())
