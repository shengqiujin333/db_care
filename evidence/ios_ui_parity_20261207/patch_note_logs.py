from pathlib import Path
p = Path('evidence/ios_ui_parity_20261207/verification_note.md')
t = p.read_text(encoding='utf-8')
old = "- 浅色与深色外观各跑一次，均 **TEST SUCCEEDED**（`simulator_uitest.log`；截图 `screenshots/simulator_dark/U*.png`）。"
new = "- 浅色与深色外观各跑一次，均 **TEST SUCCEEDED**（`simulator_uitest_light.log` / `simulator_uitest_dark.log`；深色截图 `screenshots/simulator_dark/U*.png`）。"
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('note log refs updated')
