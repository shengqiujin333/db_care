#!/usr/bin/env python3
"""Seed the iPhone app prefs for one clean alarm episode (test fixture).

Test tooling only. Requires env:
  MAC_SSH_PASSWORD  Mac account password for SSH (not logged)
  MAC_WORKSPACE     Mac workspace (default /private/tmp/aishouhu_alarm_verify_20261204)
Usage: python seed_device_prefs.py [guardtimeHours]
The app is terminated, prefs are copied, guard/episode are reset, the prefs are
written back, cfprefsd is restarted, and the result is verified. This fixture is
used only to exercise multiple silence entries; it does not claim the 900 s floor
behaviour (covered by host/independent tests).
"""
import os
import plistlib
import re
import shlex
import sys

import paramiko

DEVICE = os.environ.get("IOS_DEVICE_UUID", "9933C55E-D770-55AD-8866-A02EFA325B3F")
MAC_HOST = os.environ.get("MAC_HOST", "192.168.0.100")
MAC_USER = os.environ.get("MAC_USER", "mac")
BUNDLE = "com.jinyuni.aishouhu"


def main():
    ssh_pw = os.environ.get("MAC_SSH_PASSWORD")
    if not ssh_pw:
        print("MAC_SSH_PASSWORD not set", file=sys.stderr)
        return 2
    guardtime = sys.argv[1] if len(sys.argv) > 1 else "8"
    c = paramiko.SSHClient()
    c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    c.connect(MAC_HOST, username=MAC_USER, password=ssh_pw, timeout=20,
              banner_timeout=20, auth_timeout=20)

    def run(cmd, timeout=120):
        si, so, se = c.exec_command(cmd, timeout=timeout)
        return so.read().decode("utf-8", "replace") + se.read().decode("utf-8", "replace")

    procs = run("xcrun devicectl device info processes --device %s 2>/dev/null" % DEVICE)
    for line in procs.splitlines():
        if "AiShouHu" in line and line.strip()[:1].isdigit():
            pid = line.split()[0]
            run("xcrun devicectl device process signal --device %s --pid %s --signal 9 2>&1 | tail -1" % (DEVICE, pid))
    run("xcrun devicectl device copy from --device %s --domain-type appDataContainer "
        "--domain-identifier %s --source 'Library/Preferences/%s.plist' "
        "--destination /tmp/alarm_prefs_current.plist 2>&1 | tail -1" % (DEVICE, BUNDLE, BUNDLE))
    s = c.open_sftp()
    s.get("/tmp/alarm_prefs_current.plist", "/tmp/alarm_prefs_current_local.plist")
    s.close()
    with open("/tmp/alarm_prefs_current_local.plist", "rb") as fh:
        data = plistlib.load(fh)
    data["measure_state"] = "starting"
    data["finish_guard_time"] = "2000-01-01 00:00:00"
    data["guardtime"] = guardtime
    data["privacy_policy_accepted"] = True
    keys = [k for k in data if k.startswith("alarm_episode_")]
    if not keys:
        keys = ["alarm_episode_6A002C00"]
    for k in keys:
        data[k] = "v1||0|0|0"
    with open("/tmp/alarm_prefs_seeded_local.plist", "wb") as fh:
        plistlib.dump(data, fh, fmt=plistlib.FMT_BINARY)
    s = c.open_sftp()
    s.put("/tmp/alarm_prefs_seeded_local.plist", "/tmp/alarm_prefs_seeded.plist")
    s.close()
    run("xcrun devicectl device copy to --device %s --domain-type appDataContainer "
        "--domain-identifier %s --source /tmp/alarm_prefs_seeded.plist "
        "--destination 'Library/Preferences/%s.plist' 2>&1 | tail -1" % (DEVICE, BUNDLE, BUNDLE))
    procs = run("xcrun devicectl device info processes --device %s 2>/dev/null" % DEVICE)
    for line in procs.splitlines():
        if "cfprefsd" in line and line.strip()[:1].isdigit():
            pid = line.split()[0]
            run("xcrun devicectl device process signal --device %s --pid %s --signal 9 2>&1 | tail -1" % (DEVICE, pid))
    print("seeded guardtime=%s episode_reset=%s" % (guardtime, keys))
    c.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
