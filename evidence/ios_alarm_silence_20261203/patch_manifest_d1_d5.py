import bisect
from pathlib import Path

p = Path('file_manifest.txt')
lines = p.read_text(encoding='utf-8').splitlines()

updates = {
    'ios/AiShouHu/App/MainTabView.swift':
        '三页签壳：TabView(selection:) 绑定 AppState.selectedTab；通知点击可切回首页/卡片墙',
    'ios/AiShouHu/Platform/Alarm/AlarmController.swift':
        '报警控制器：循环 alarm.wav（缺失降级系统音）、1.7s 震动、通知授权/投递真实结果、类别/停止动作、统一静音与通知点击路由',
    'ios/AiShouHu/App/AppState.swift':
        '应用状态入口：本地域/读数管线/BLE/MQTT/上传/报警控制器接线；守护停止或到期静音；通知点击切回首页',
    'ios/AiShouHu/Features/Home/HomeView.swift':
        '首页：守护/链路/卡片墙；报警横幅与停止报警、卡片严重级别、真实 24h 记录；停止按钮先静音再关守护',
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEpisodeTracker.swift':
        '普通报警 episode 去重：key/900s floor/24h/清除语义/紧急排除；×10 量化对齐 Kotlin roundToInt',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEpisodeTrackerTests.swift':
        'episode 去重矩阵（899999/900000/900001、24h、损坏、清除、紧急排除、序列化、半值舍入）',
    'evidence/ios_alarm_silence_20261203/verification_note.md':
        '报警与静音实现证据：范围、测试矩阵、构建/模拟器/真机状态、D1–D5 独立复验修复、NOT EXECUTED、敏感信息边界',
    'artifacts/ios_implementation.md':
        'iOS 实现交付说明（脚手架/本地域/BLE/MQTT 上传/报警静音；含 D1–D5 复验修复；测试与证据索引）',
    'ios/README.md':
        'iOS 工程说明：目录/构建/验证/权限/已知差异；报警与静音增量、D1–D5 修复与 NOT EXECUTED 记录',
}

new_entries = {
    'evidence/ios_alarm_silence_20261203/patch_fix_d1_d5.py':
        '可复现脚本：D1–D5 修复（通知真实结果、音频降级、通知路由、静音顺序、舍入）',
    'evidence/ios_alarm_silence_20261203/patch_fix_wait_and_tests.py':
        '可复现脚本：通知回调有界等待与 D5 半值测试',
    'evidence/ios_alarm_silence_20261203/patch_docs_d1_d5.py':
        '可复现脚本：verification note/README/实现说明的 D1–D5 修复记录',
    'evidence/ios_alarm_silence_20261203/run_independent_alarm_tests.py':
        '运行测试者独立报警包（路径依赖当前 Core）的 Mac SSH 脚本',
    'evidence/ios_alarm_silence_20261203/independent_alarm_tests_after_d1_d5.log':
        '独立报警包修复后复跑日志：26 tests / 0 failures',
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
print('manifest updated lines=', len(out))
