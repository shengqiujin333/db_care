from pathlib import Path

p = Path('file_manifest.txt')
lines = p.read_text(encoding='utf-8').splitlines()

updates = {
    'ios/AiShouHu/Platform/Storage/LocalDataStore.swift':
        '本地域：设备/参数/SQLite/上传/守护/报警；报告窗口用本地日历生成与缓存、最新读数恢复',
    'ios/AiShouHu/Platform/Preferences/PreferencesStore.swift':
        '偏好读写：同名键、设备映射、整数写入；新增报告同日去重键',
    'ios/AiShouHu/App/AppState.swift':
        '应用状态入口：本地域/管线/BLE/MQTT/上传/报警/报告协调器接线；前后台补做与报告路由',
    'ios/AiShouHu/App/AiShouHuApp.swift':
        '应用入口：AppDelegate 适配、场景生命周期、窗口级单击静音',
    'ios/AiShouHu/Platform/Alarm/AlarmController.swift':
        '报警控制器：副作用/静音/通知 delegate；报告通知路由优先，不误触报警静音',
    'ios/AiShouHu/Features/Profile/ReportView.swift':
        '报告页：缓存/生成时间/空态/手动生成进度与禁用；走 ReportCoordinator',
    'ios/AiShouHu/Features/Profile/ProfileView.swift':
        '我的：账户/网关/传感器/报告入口；报告通知点击自动打开报告页；按钮点击区域隔离',
    'ios/AiShouHu/Platform/Diagnostics/AppLog.swift':
        '结构化日志入口（lifecycle/privacy/storage/ble/mqtt/upload/alarm/report；不含凭据）',
    'ios/AiShouHu.xcodeproj/project.pbxproj':
        'Xcode 工程：报警/账户/扫码/详情/图表/报告协调器/AppDelegate 源文件与资源注册',
    'artifacts/ios_implementation.md':
        'iOS 实现交付说明（脚手架/本地域/BLE/MQTT/报警/UI/报告后台；测试与证据索引）',
    'ios/README.md':
        'iOS 工程说明：目录/构建/验证/权限/已知差异；报告后台增量与 NOT EXECUTED 记录',
    'evidence/ios_local_data_20261202/check_swift_syntax.py':
        'Swift tree-sitter 结构检查（含报告窗口/协调器目标）',
}

new_entries = {
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Report/ReportWindow.swift':
        '报告窗口/调度纯规则：昨日本地窗口、日期键、HH:mm 解析、下次 07:00、补做条件',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReportWindowTests.swift':
        '报告窗口边界测试：跨月/闰日/跨年/DST/时区、07:00、补做去重',
    'ios/AiShouHu/Platform/Report/ReportCoordinator.swift':
        '报告协调器：BGTaskScheduler 注册/提交/取消、启动/回前台补做、缓存、通知、通知路由',
    'ios/AiShouHu/Platform/Background/AppDelegate.swift':
        'AppDelegate：启动期 BGTaskScheduler 注册、进入后台排定报告任务',
    'evidence/ios_report_background_20261213/verification_note.md':
        '报告后台实现证据：窗口/文本/缓存/BGTask/通知/测试/NOT EXECUTED',
    'evidence/ios_report_background_20261213/evidence_test.yaml':
        'TestEvidence 索引：指向报告后台验证说明',
    'evidence/ios_report_background_20261213/simulator_report_manual.log':
        '模拟器报告手动生成 UI 用例日志（TEST SUCCEEDED）',
    'evidence/ios_report_background_20261213/device_report_manual.log':
        '真机 iPhone 13 报告手动生成 UI 用例日志（TEST SUCCEEDED）',
    'evidence/ios_report_background_20261213/patch_report_window_app.py':
        '可复现脚本：报告窗口接入 LocalDataStore 与同日键',
    'evidence/ios_report_background_20261213/patch_appstate_report.py':
        '可复现脚本：AppState 报告协调器/前台补做/通知路由接线',
    'evidence/ios_report_background_20261213/patch_pbxproj_report.py':
        '可复现脚本：pbxproj 注册报告协调器与 AppDelegate',
    'evidence/ios_report_background_20261213/patch_report_outcome.py':
        '可复现脚本：后台任务无设备/同日跳过与完成结果',
    'evidence/ios_report_background_20261213/add_report_smoke_test.py':
        '可复现脚本：测试工程追加报告手动生成用例',
    'evidence/ios_report_background_20261213/patch_docs_report.py':
        '可复现脚本：README/实现说明的报告后台章节',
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
print('manifest report updated')
