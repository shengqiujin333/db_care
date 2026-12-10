from pathlib import Path

p = Path('file_manifest.txt')
lines = p.read_text(encoding='utf-8').splitlines()

updates = {
    'ios/AiShouHu/Features/Settings/SettingsView.swift':
        '设定：全局/每设备参数编辑、默认按钮、0..100 两位小数校验、保存提示（与 Android 对等）',
    'ios/AiShouHu/Features/Profile/ProfileView.swift':
        '我的：登录状态、12 位网关编码保存/扫码/未登录提示、传感器注册/扫码/≤9、报告与网关入口',
    'ios/AiShouHu/Features/Profile/SensorListView.swift':
        '传感器列表：name→id 排序、计数、单项/多选批量删除、参数清理、空态',
    'ios/AiShouHu/Features/Profile/ReportView.swift':
        '报告页：真实昨日统计生成/缓存/生成时间/空态/重新生成与禁用',
    'ios/AiShouHu/Features/Home/HomeView.swift':
        '首页：守护/链路/卡片墙/空态；四态 chip、sparkline、相对时间、报警文案、详情入口',
    'ios/AiShouHu/App/AppState.swift':
        '应用状态入口：本地域/读数管线/BLE/MQTT/上传/报警接线；启动恢复最新读数、通知路由',
    'ios/AiShouHu/Platform/Storage/LocalDataStore.swift':
        '本地域：设备/参数/SQLite/上传/守护/报警；最新读数恢复、昨日报告生成与缓存',
    'ios/AiShouHu/Platform/Reading/ReadingPipeline.swift':
        '读数管线 App 适配：报警环境、展示缓存与启动 hydrate',
    'ios/AiShouHu/Platform/Preferences/PreferencesStore.swift':
        '偏好读写：同名键、设备映射、整数写入（LOGIN_CNT）',
    'ios/AiShouHu/Features/Components/BrandTheme.swift':
        '品牌色/字体/卡片/状态 chip/降级提示；图表湿度色（iOS 14 兼容）',
    'ios/AiShouHu.xcodeproj/project.pbxproj':
        'Xcode 工程：报警/窗口手势/账户/扫码/详情/图表源文件与资源注册',
    'evidence/ios_local_data_20261202/check_swift_syntax.py':
        'Swift tree-sitter 结构检查：加入 UI 对等新增源文件与测试（86 文件）',
    'artifacts/ios_implementation.md':
        'iOS 实现交付说明（脚手架/本地域/BLE/MQTT/报警/界面交互对等；测试与证据索引）',
    'ios/README.md':
        'iOS 工程说明：目录/构建/验证/权限/已知差异；UI 对等增量与 NOT EXECUTED 记录',
}

new_entries = {
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/UI/UIParityRules.swift':
        'UI 纯规则：设定数值/24h 范围/账户校验/报告文本生成（可宿主测试）',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UIParityRulesTests.swift':
        'UI 规则与报告生成测试（数值边界、范围、账户、无设备/分节/建议）',
    'ios/AiShouHu/Platform/Cloud/AccountService.swift':
        '账户 HTTP 客户端：sendVerificationCode/verifyCode/register/login/setmac（仅 2xx 成功）',
    'ios/AiShouHu/Features/Profile/AccountView.swift':
        '账户页：登录/注册互斥、验证码倒计时、密码校验、退出/注销/忘记密码/联系',
    'ios/AiShouHu/Features/Profile/CodeScannerView.swift':
        'AVFoundation 扫码页：二维码/条码，相机权限拒绝可见降级',
    'ios/AiShouHu/Features/Detail/DeviceDetailView.swift':
        '设备详情：最新读数/高温强调/规则原文/双轴图/24h 范围校验/报警列表',
    'ios/AiShouHu/Features/Home/SparklineView.swift':
        '卡片温度 sparkline：最近 30 点真实 SQLite 数据，无坐标/网格',
    'evidence/ios_ui_parity_20261207/verification_note.md':
        'UI 对等实现证据：范围、测试/构建、模拟器/真机 UI、NOT EXECUTED、已知差异',
    'evidence/ios_ui_parity_20261207/evidence_test.yaml':
        'TestEvidence 索引：指向 UI 对等验证说明',
    'evidence/ios_ui_parity_20261207/simulator_uitest.log':
        '模拟器 UI 导航/空态用例日志（浅色/深色均通过）',
    'evidence/ios_ui_parity_20261207/device_uitest.log':
        '真机 iPhone 13 UI 导航/空态用例日志（TEST SUCCEEDED）',
    'evidence/ios_ui_parity_20261207/screenshots/device/manifest.json':
        '真机 XCUITest 截图附件清单（U1–U7）',
    'evidence/ios_ui_parity_20261207/screenshots/simulator_dark/manifest.json':
        '模拟器深色外观 XCUITest 截图附件清单（U1–U7）',
    'evidence/ios_ui_parity_20261207/patch_report.py':
        '可复现脚本：报告生成与缓存接线',
    'evidence/ios_ui_parity_20261207/patch_home_detail.py':
        '可复现脚本：首页详情入口、sparkline、相对时间、移除旧详情占位',
    'evidence/ios_ui_parity_20261207/patch_pbxproj_ui.py':
        '可复现脚本：pbxproj 注册账户/扫码/详情/图表源文件',
    'evidence/ios_ui_parity_20261207/patch_ui_polish.py':
        '可复现脚本：传感器计数、账户按钮、图表重复时间点、主线程报告查询',
    'evidence/ios_ui_parity_20261207/patch_hydration.py':
        '可复现脚本：最新读数恢复与详情默认范围（第一段）',
    'evidence/ios_ui_parity_20261207/patch_hydration2.py':
        '可复现脚本：最新读数恢复与详情默认范围（补充）',
    'evidence/ios_ui_parity_20261207/patch_syntax_targets_ui.py':
        '可复现脚本：结构检查加入 UI 文件',
    'evidence/ios_ui_parity_20261207/prepare_ui_harness.py':
        '可复现脚本：生成只读测试者工程副本与 UI 导航用例',
    'evidence/ios_ui_parity_20261207/collect_screenshots.py':
        '可复现脚本：从 xcresult 导出真机/模拟器截图',
    'evidence/ios_ui_parity_20261207/set_sim_appearance.py':
        '可复现脚本：切换模拟器浅色/深色外观',
    'evidence/ios_ui_parity_20261207/patch_docs_ui.py':
        '可复现脚本：README/实现说明的 UI 对等章节',
    'evidence/ios_ui_parity_20261207/uitest_harness_ui/run_ble_uitests.sh':
        '只读测试者工程副本的运行脚本',
    'evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests/TesterShellUITests.swift':
        'UI 对等导航/空态 XCUITest（U1–U7 截图）',
    'evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests.xcodeproj/project.pbxproj':
        'UI 对等测试工程文件（只读副本）',
    'evidence/ios_ui_parity_20261207/uitest_harness_ui/TesterUITests.xcodeproj/xcshareddata/xcschemes/TesterUITests.xcscheme':
        'UI 对等测试 scheme',
}

for i in range(1, 8):
    names = {
        1: ('U1_home', '首页空态'),
        2: ('U2_settings', '设定页'),
        3: ('U3_profile', '我的页'),
        4: ('U4_account', '账户页'),
        5: ('U5_sensor_list_empty', '传感器列表空态'),
        6: ('U6_report_empty', '报告空态'),
        7: ('U7_gateway_settings', '网关与上传设置'),
    }[i]
    new_entries[f'evidence/ios_ui_parity_20261207/screenshots/device/{names[0]}.png'] = f'真机 iPhone 13 UI 截图：{names[1]}'
    new_entries[f'evidence/ios_ui_parity_20261207/screenshots/simulator_dark/{names[0]}.png'] = f'模拟器深色外观 UI 截图：{names[1]}'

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
print('manifest updated', len(out))
