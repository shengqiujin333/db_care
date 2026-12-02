#!/usr/bin/env python3
"""Verify the iOS source + independent tests copied to the Mac match the workspace byte-for-byte."""
import hashlib
import os
import posixpath
import sys
import warnings

warnings.filterwarnings("ignore")
import paramiko

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
REMOTE = "/tmp/aishouhu_localdata_verify_20261202"
SUBDIRS = ("ios", "scripts/ios", "evidence/ios_localdata_verify_20261202")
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
    c.connect(HOST, username=USER, password=pw, timeout=20, banner_timeout=20,
              auth_timeout=20, allow_agent=False, look_for_keys=False)
    ok = True
    try:
        sftp = c.open_sftp()
        total = 0
        for sub in SUBDIRS:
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
                    h = hashlib.sha256()
                    with sftp.open(rp, "rb") as fh:
                        for b in iter(lambda: fh.read(1 << 20), b""):
                            h.update(b)
                    remote[posixpath.relpath(rp, rbase)] = h.hexdigest()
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
                print("HASH_DIFF", sub + "/" + k)
        sftp.close()
        print("RESULT: %s (%d files compared)" % ("MATCH" if ok else "MISMATCH", total))
        return 0 if ok else 1
    finally:
        c.close()


if __name__ == "__main__":
    sys.exit(main())
