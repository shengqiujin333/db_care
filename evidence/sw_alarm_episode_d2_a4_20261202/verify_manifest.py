import os

repo = r"D:/mypro/beiwo2/AIP"
dir_rel = "evidence/sw_alarm_episode_d2_a4_20261202"
manifest = os.path.join(repo, "file_manifest.txt")

entries = []
for line in open(manifest, encoding="utf-8"):
    line = line.rstrip("\n")
    if line.startswith("#") or not line.strip():
        continue
    parts = [p.strip() for p in line.split("|")]
    if len(parts) < 2:
        continue
    entries.append(parts[0])

ours = [e for e in entries if e.startswith(dir_rel)]
dups = sorted({e for e in ours if ours.count(e) > 1})
missing = []
for e in ours:
    if e.endswith("/"):
        if not os.path.isdir(os.path.join(repo, e.rstrip("/"))):
            missing.append(e)
    else:
        if not os.path.isfile(os.path.join(repo, e)):
            missing.append(e)

actual = []
for name in sorted(os.listdir(os.path.join(repo, dir_rel))):
    if os.path.isfile(os.path.join(repo, dir_rel, name)):
        actual.append(f"{dir_rel}/{name}")
unlisted = [a for a in actual if a not in ours]

print("manifest entries for dir:", len(ours))
print("actual files:", len(actual))
print("duplicates:", dups)
print("missing paths:", missing)
print("unlisted files:", unlisted)
