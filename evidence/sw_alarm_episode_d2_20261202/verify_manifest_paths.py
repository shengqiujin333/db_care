import os
import sys

repo = sys.argv[1]
prefix = "evidence/sw_alarm_episode_d2_20261202/"
listed = set()
missing = []
with open(os.path.join(repo, "file_manifest.txt"), encoding="utf-8") as f:
    for line in f:
        if not line.startswith(prefix):
            continue
        path = line.split("|", 1)[0].strip()
        listed.add(path)
        full = os.path.join(repo, path)
        if path.endswith("/"):
            if not os.path.isdir(full):
                missing.append(path)
        elif not os.path.isfile(full):
            missing.append(path)

actual = set()
base = os.path.join(repo, prefix)
for root, dirs, files in os.walk(base):
    for name in files:
        rel = os.path.relpath(os.path.join(root, name), repo).replace("\\", "/")
        actual.add(rel)

unlisted = sorted(actual - listed)
print("manifest entries for %s: %d" % (prefix, len(listed)))
print("missing paths:", missing if missing else "none")
print("unlisted files:", unlisted if unlisted else "none")
