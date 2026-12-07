import bisect
from pathlib import Path

p = Path('file_manifest.txt')
lines = p.read_text(encoding='utf-8').splitlines()
path = 'evidence/ios_alarm_silence_20261203/patch_note_preamble.py'
entry = path + ' | active | 可复现脚本：verification_note 前置说明（第 4 项 TEST_PASS 复核、Mac 地址 .103/.100 记录）'
assert not any(l.split('|')[0].strip() == path for l in lines if l.strip() and not l.startswith('#'))
insert_at = len(lines)
for i, line in enumerate(lines):
    if not line.strip() or line.startswith('#'):
        continue
    if line.split('|')[0].strip() > path:
        insert_at = i
        break
lines.insert(insert_at, entry)
p.write_text('\n'.join(lines) + '\n', encoding='utf-8', newline='\n')
print('manifest inserted')
