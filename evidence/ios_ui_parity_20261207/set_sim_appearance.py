#!/usr/bin/env python3
"""Set simulator appearance (light/dark) for UI evidence."""
from __future__ import annotations
import os
import sys
import warnings

warnings.filterwarnings("ignore")
import paramiko

HOST = os.environ.get("MAC_HOST", "192.168.0.100")
USER = os.environ.get("MAC_USER", "mac")
DEVICE = os.environ.get("SIM_DEVICE", "99E3934E-56AC-4B55-B468-EAD0E9ED2DA7")
MODE = sys.argv[1] if len(sys.argv) > 1 else "dark"

password = os.environ.get("MAC_SSH_PASSWORD")
if not password:
    raise SystemExit("MAC_SSH_PASSWORD not set")
client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect(HOST, username=USER, password=password, timeout=25, allow_agent=False, look_for_keys=False)
try:
    _, stdout, stderr = client.exec_command(f"xcrun simctl ui {DEVICE} appearance {MODE} 2>&1", timeout=120)
    print(stdout.read().decode("utf-8", "replace").strip())
    print(stderr.read().decode("utf-8", "replace").strip())
finally:
    client.close()
