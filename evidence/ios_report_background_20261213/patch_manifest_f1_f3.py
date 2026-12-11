from pathlib import Path

p = Path('file_manifest.txt')
lines = p.read_text(encoding='utf-8').splitlines()

updates = {
    'ios/AiShouHu/Features/Profile/ProfileView.swift':
        '我的：登录/网关/传感器/报告入口；报告入口生成进度/禁用后打开；按钮点击区域隔离',
    'ios/AiShouHu/Features/Profile/ReportView.swift':
        '报告页：缓存/生成时间/空态；生成前显示进度/禁用、完成后短暂保留再恢复；移除重复标题',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UIParityRulesTests.swift':
        'UI 规则与报告测试（含多设备排序/阈值 4/5 边界/多设备无样本）',
    'evidence/ios_report_background_20261213/verification_note.md':
        '报告后台实现证据：窗口/文本/缓存/BGTask/通知/测试/F1–F3 修复/NOT EXECUTED',
    'artifacts/ios_implementation.md':
        'iOS 实现交付说明（含报告后台、F1–F3 修复；测试与证据索引）',
    'ios/README.md':
        'iOS 工程说明：UI/报告后台增量、244 测试与 NOT EXECUTED 记录',
    'evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests/TesterShellUITests.swift':
        '测试工程副本：测试者 UI 套件 + 报告手动生成/进度禁用 + F-UI-01 隔离用例',
}

new_entries = {
    'evidence/ios_report_background_20261213/simulator_report_progress.log':
        '模拟器报告进度/禁用用例日志（TEST SUCCEEDED）',
    'evidence/ios_report_background_20261213/device_report_progress_attempt.log':
        '真机报告进度用例尝试日志：UI 自动化初始化超时（NOT EXECUTED）',
    'evidence/ios_report_background_20261213/patch_f2_f3.py':
        '可复现脚本：F2 进度/禁用与 F3 标题重复修复',
    'evidence/ios_report_background_20261213/add_progress_test.py':
        '可复现脚本：测试工程追加报告进度/禁用用例',
    'evidence/ios_report_background_20261213/fix_progress_test.py':
        '可复现脚本：进度用例元素查询修正',
    'evidence/ios_report_background_20261213/remove_entry_progress_assert.py':
        '可复现脚本：入口进度断言调整为页面进度验证',
    'evidence/ios_report_background_20261213/patch_docs_f1_f3.py':
        '可复现脚本：更新 F1–F3 修复证据/实现说明/README',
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
print('manifest F1-F3 updated')
