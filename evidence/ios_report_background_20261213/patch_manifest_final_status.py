from pathlib import Path

p = Path('file_manifest.txt')
lines = p.read_text(encoding='utf-8').splitlines()
new_entries = {
    'evidence/ios_report_background_20261213/patch_f3_entry_flow.py':
        '可复现脚本：入口先打开报告页、无缓存时页面生成，修正 F3 空态/标题问题',
    'evidence/ios_report_background_20261213/fix_report_smoke_test.py':
        '可复现脚本：报告冒烟用例等待生成按钮的修正',
    'evidence/ios_report_background_20261213/patch_docs_final_status.py':
        '可复现脚本：更新 F1–F3 最终状态、README 与实现说明',
    'evidence/ios_report_background_20261213/device_report_progress_attempt.log':
        '真机报告进度用例尝试日志：XCTest 自动化初始化超时，NOT EXECUTED',
}
paths = [line.split('|')[0].strip() for line in lines if line.strip() and not line.startswith('#')]
for path, purpose in new_entries.items():
    if path in paths:
        # keep existing entry if already present; update purpose below
        continue
    entry = f"{path} | active | {purpose}"
    insert_at = len(lines)
    for i, line in enumerate(lines):
        if not line.strip() or line.startswith('#'):
            continue
        if line.split('|')[0].strip() > path:
            insert_at = i
            break
    lines.insert(insert_at, entry)
    paths.append(path)

for i, line in enumerate(lines):
    if line.startswith('evidence/ios_report_background_20261213/device_report_progress_attempt.log |'):
        lines[i] = 'evidence/ios_report_background_20261213/device_report_progress_attempt.log | active | 真机报告进度用例尝试日志：XCTest 自动化初始化超时，NOT EXECUTED'

p.write_text('\n'.join(lines) + '\n', encoding='utf-8', newline='\n')
print('manifest final status updated')
