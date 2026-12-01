"""从 aapt xmltree 输出提取组件清单，确认 atest 接收器只在 A-TEST 清单中且 exported。"""
import re
from pathlib import Path

OUT = Path(__file__).resolve().parent
FILES = {
    "debug": OUT / "23_manifest_debug.txt",
    "atest": OUT / "23a_manifest_atest.txt",
    "release": OUT / "23b_manifest_release.txt",
}

lines_out = ["# 清单组件明细（从 xmltree 提取；不含设备操作）", ""]
for name, path in FILES.items():
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines()
    receivers = []
    for i, line in enumerate(lines):
        if "E: receiver" in line:
            block = [line]
            for follow in lines[i + 1:i + 12]:
                if follow.strip().startswith("E: ") or follow.strip().startswith("A: "):
                    if follow.strip().startswith("E: "):
                        break
                block.append(follow)
                if any('android:name' in b for b in block) and any('android:exported' in b for b in block):
                    break
            joined = "\n".join(block)
            nm = re.search(r'android:name(?:\([^)]*\))?="([^"]+)"', joined)
            receivers.append((nm.group(1) if nm else "?", "exported" in joined))
    atest_lines = [f"{i+1}: {ln.strip()}" for i, ln in enumerate(lines) if "atest" in ln]
    lines_out.append(f"## {name}")
    lines_out.append(f"receiver_count={len(receivers)}")
    for nm, exported in receivers:
        lines_out.append(f"  receiver={nm} exported={exported}")
    lines_out.append(f"atest_marker_lines={len(atest_lines)}")
    lines_out.extend("  " + ln for ln in atest_lines)
    lines_out.append("")

(OUT / "23d_manifest_components.txt").write_text("\n".join(lines_out), encoding="utf-8")
print("\n".join(lines_out))
