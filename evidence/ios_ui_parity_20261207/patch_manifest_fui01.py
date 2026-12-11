from pathlib import Path

p = Path('file_manifest.txt')
lines = p.read_text(encoding='utf-8').splitlines()

updates = {
    'evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests/TesterShellUITests.swift':
        '测试工程副本：测试者 UI 套件 + F-UI-01 同行按钮隔离用例',
}

new_entries = {
    'evidence/ios_ui_parity_20261207/device_uitest_isolation.log':
        '真机 iPhone 13 F-UI-01 同行按钮隔离用例日志（TEST SUCCEEDED）',
    'evidence/ios_ui_parity_20261207/simulator_uitest_isolation.log':
        '模拟器 F-UI-01 同行按钮隔离用例日志（TEST SUCCEEDED）',
    'evidence/ios_ui_parity_20261207/add_isolation_test.py':
        '可复现脚本：在测试工程副本追加 F-UI-01 隔离用例',
    'evidence/ios_ui_parity_20261207/patch_docs_fui01.py':
        '可复现脚本：更新 README/实现说明/证据的 F-UI-01 修复记录',
}

paths = [line.split('|')[0].strip() for line in lines if line.strip() and not line.startswith('#')]
missing = [u for u in updates if u not in paths]
assert not missing, missing
dupes = [n for n in new_entries if n in paths]
assert not dupes, dupes

out = []
for line in lines:
    if not line.strip() or line.startswith('#'):
        out.append(line)
        continue
    path = line.split('|')[0].strip()
    if path in updates:
        out.append(f"{path} | active | {updates[path]}")
    else:
        out.append(line)

for path, purpose in new_entries.items():
    entry = f"{path} | active | {purpose}"
    insert_at = len(out)
    for i, line in enumerate(out):
        if not line.strip() or line.startswith('#'):
            continue
        if line.split('|')[0].strip() > path:
            insert_at = i
            break
    out.insert(insert_at, entry)

p.write_text('\n'.join(out) + '\n', encoding='utf-8', newline='\n')
print('manifest fui01 updated')
