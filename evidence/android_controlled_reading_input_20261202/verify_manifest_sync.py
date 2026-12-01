"""补齐 update_manifest_entries.py 条目、删除临时枚举脚本，并核对目录内文件与清单一致。"""
import os
from pathlib import Path

ROOT = Path("D:/mypro/beiwo2/AIP")
MANIFEST = ROOT / "file_manifest.txt"
EVID = "evidence/android_controlled_reading_input_20261202/"

tmp = ROOT / EVID / "list_evidence_prefixes.py"
if tmp.exists():
    tmp.unlink()
    print("removed temp:", tmp.name)

lines = MANIFEST.read_text(encoding="utf-8").splitlines()
entry = (EVID + "update_manifest_entries.py | active | 只读清单维护脚本：插入本项产物/证据条目、"
         "更新两个被修改源码描述并逐条核对路径存在")
if not any(l.startswith(EVID + "update_manifest_entries.py |") for l in lines):
    idx = next(i for i, l in enumerate(lines) if l.startswith(EVID + "test_evidence.md |"))
    lines.insert(idx + 1, entry)
    MANIFEST.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("added manifest entry for update_manifest_entries.py")

manifest_paths = {l.split(" | ")[0] for l in MANIFEST.read_text(encoding="utf-8").splitlines() if l.strip()}
actual = sorted(p.relative_to(ROOT).as_posix() for p in (ROOT / EVID).iterdir() if p.is_file())
missing = [p for p in actual if p not in manifest_paths]
extra = [p for p in manifest_paths if p.startswith(EVID) and not (ROOT / p).exists()]
print("dir_files:", len(actual))
print("not_in_manifest:", missing)
print("manifest_but_missing_on_disk:", extra)
print("artifact_tracked:", "artifacts/android_implementation_controlled_reading_input.md" in manifest_paths)
