#!/usr/bin/env python3
"""Run one alarm UI test on the real iPhone with the signed runner.

Test tooling only. Requires env:
  MAC_SSH_PASSWORD  Mac account password for SSH (not logged)
  MAC_UNLOCK_PW     Mac login keychain password (optional; defaults to MAC_SSH_PASSWORD)
  MAC_WORKSPACE     Mac workspace (default /private/tmp/aishouhu_alarm_verify_20261204)
Usage: python run_device_test.py <testMethod> <tag>
The app under test must already be the signed build installed on the device.
"""
import os
import shlex
import sys

import paramiko

DEVICE = os.environ.get("IOS_DEVICE_DEST", "00008110-001179523E53801E")
DEVICE_UUID = os.environ.get("IOS_DEVICE_UUID", "9933C55E-D770-55AD-8866-A02EFA325B3F")
MAC_HOST = os.environ.get("MAC_HOST", "192.168.0.100")
MAC_USER = os.environ.get("MAC_USER", "mac")
MAC_WORKSPACE = os.environ.get("MAC_WORKSPACE", "/private/tmp/aishouhu_alarm_verify_20261204")
KEYCHAIN = "/Users/mac/Library/Keychains/login.keychain-db"


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    test, tag = sys.argv[1], sys.argv[2]
    ssh_pw = os.environ.get("MAC_SSH_PASSWORD")
    unlock_pw = os.environ.get("MAC_UNLOCK_PW") or ssh_pw
    if not ssh_pw or not unlock_pw:
        print("MAC_SSH_PASSWORD / MAC_UNLOCK_PW not set", file=sys.stderr)
        return 2
    harness = os.path.join(MAC_WORKSPACE, "evidence/ios_alarm_verify_20261204/uitest_harness_tester")
    cmd = (
        "security unlock-keychain -p %s %s >/dev/null 2>&1; echo UNLOCK_EXIT=$?; "
        "cd %s && rm -rf /tmp/alarm_dev_%s.xcresult && "
        "xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests -configuration Debug "
        "-destination 'platform=iOS,id=%s' -derivedDataPath /tmp/alarm_device_uitest_dd "
        "DEVELOPMENT_TEAM=M72X5MLWSN CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates "
        "CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY='Apple Development' "
        "OTHER_CODE_SIGN_FLAGS='--keychain %s' "
        "-only-testing:TesterUITests/TesterShellUITests/%s "
        "-resultBundlePath /tmp/alarm_dev_%s.xcresult > /tmp/alarm_dev_%s.log 2>&1; echo TEST_EXIT=$?; "
        "/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/alarm_dev_%s.log | tail -40"
    ) % (shlex.quote(unlock_pw), KEYCHAIN, harness, tag, DEVICE, KEYCHAIN, test, tag, tag, tag)
    c = paramiko.SSHClient()
    c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    c.connect(MAC_HOST, username=MAC_USER, password=ssh_pw, timeout=20,
              banner_timeout=20, auth_timeout=20)
    si, so, se = c.exec_command(cmd, timeout=1500)
    out = so.read().decode("utf-8", "replace")
    err = se.read().decode("utf-8", "replace")
    safe = "\n".join(l for l in (out + err).splitlines() if unlock_pw not in l)
    print(safe)
    c.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
