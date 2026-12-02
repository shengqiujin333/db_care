#!/usr/bin/env python3
"""Independently verify the source tree copied to the authorized Mac matches
the current Windows working tree byte-for-byte (SHA-256 per file).

Reads credentials only from the local environment; never writes them to disk.
Usage: MAC_SSH_PASSWORD=... python mac_source_sync_check.py
"""
import hashlib
import os
import posixpath
import sys
import warnings

warnings.filterwarnings("ignore")
import paramiko

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
REMOTE = "/tmp/aishouhu_tester_20261202"
HOST = os.environ.get("MAC_HOST", "192.168.0.100")
USER = os.environ.get("MAC_USER", "mac")


def local_hashes(sub):
    result = {}
    base = os.path.join(ROOT, sub)
    for cur, _dirs, files in os.walk(base):
        for f in files:
            p = os.path.join(cur, f)
            rel = os.path.relpath(p, base).replace("\\", "/")
            h = hashlib.sha256()
            with open(p, "rb") as fh:
                for b in iter(lambda: fh.read(1 << 20), b""):
                    h.update(b)
            result[rel] = h.hexdigest()
    return result


def main():
    pw = os.environ.get("MAC_SSH_PASSWORD")
    if not pw:
        print("MAC_SSH_PASSWORD not set", file=sys.stderr)
        return 2
    c = paramiko.SSHClient()
    c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    c.connect(HOST, username=USER, password=pw, timeout=20,
              banner_timeout=20, auth_timeout=20, allow_agent=False,
              look_for_keys=False)
    try:
        sftp = c.open_sftp()
        ok = True
        total = 0
        for sub in ("ios", "scripts/ios"):
            local = local_hashes(sub)
            rbase = posixpath.join(REMOTE, sub)
            remote = {}
            stack = [rbase]
            while stack:
                cur = stack.pop()
                for entry in sftp.listdir_attr(cur):
                    rp = posixpath.join(cur, entry.filename)
                    if entry.st_mode & 0o040000:
                        stack.append(rp)
                        continue
                    rel = posixpath.relpath(rp, rbase)
                    h = hashlib.sha256()
                    with sftp.open(rp, "rb") as fh:
                        for b in iter(lambda: fh.read(1 << 20), b""):
                            h.update(b)
                    remote[rel] = h.hexdigest()
            total += len(local)
            missing = sorted(set(local) - set(remote))
            extra = sorted(set(remote) - set(local))
            diff = sorted(k for k in local if k in remote and local[k] != remote[k])
            print("== %s: local=%d remote=%d" % (sub, len(local), len(remote)))
            for k in missing:
                ok = False
                print("MISSING_ON_MAC", sub + "/" + k)
            for k in extra:
                ok = False
                print("EXTRA_ON_MAC", sub + "/" + k)
            for k in diff:
                ok = False
                print("HASH_DIFF", sub + "/" + k, local[k], remote[k])
            # record key file digests for the report
            if sub == "ios":
                for key in (
                    "AiShouHu/Features/Legal/LegalDocumentView.swift",
                    "AiShouHu.xcodeproj/project.pbxproj",
                    "AiShouHu/Resources/Info.plist",
                    "Packages/AiShouHuCore/Package.swift",
                    "AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
                    "Config/Base.xcconfig",
                    "AiShouHu/Resources/AiShouHu.entitlements",
                    "README.md",
                ):
                    print("KEY %s %s" % (key, local.get(key, "ABSENT")))
        sftp.close()
        print("RESULT: %s (%d files compared)" % ("MATCH" if ok else "MISMATCH", total))
        return 0 if ok else 1
    finally:
        c.close()


if __name__ == "__main__":
    sys.exit(main())
