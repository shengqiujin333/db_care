import bisect
from pathlib import Path

p = Path('file_manifest.txt')
lines = p.read_text(encoding='utf-8').splitlines()

updates = {
    'ios/AiShouHu.xcodeproj/project.pbxproj':
        'Xcode 工程：加入 Platform/Alarm 源文件、WindowTapSilencer 与 alarm.wav 资源（含 FFE0/FFE2/FFE3 与 CA 引用）',
    'ios/AiShouHu/App/AiShouHuApp.swift':
        '应用入口：隐私/权限/场景生命周期；安装窗口级单击静音（不吞按钮/导航/页签）',
    'ios/AiShouHu/App/AppState.swift':
        '应用状态入口：本地域/读数管线/BLE/MQTT/上传/报警控制器接线；守护停止或到期统一静音',
    'ios/AiShouHu/Features/Home/HomeView.swift':
        '首页：守护倒计时/链路/卡片墙；报警横幅与“停止报警”、卡片严重级别/文案、详情页真实 24h 报警记录',
    'ios/AiShouHu/Platform/Diagnostics/AppLog.swift':
        '结构化日志入口（含 privacy/storage/ble/mqtt/upload/alarm 分类；不含凭据）',
    'ios/AiShouHu/Platform/Reading/ReadingPipeline.swift':
        '读数管线 App 适配：实现 AlarmPipelineEnvironment，接入参数/基准/事件/门控入库/入队/展示/副作用',
    'ios/AiShouHu/Platform/Storage/LocalDataStore.swift':
        '本地域：设备/参数/SQLite v3/上传待发箱/守护；报警参数解析、基准查询、alarm_events、episode 与 24h 记录',
    'ios/README.md':
        'iOS 工程说明：目录/构建/验证/权限/已知差异；新增报警与静音增量、真机 NOT EXECUTED 记录',
    'artifacts/ios_implementation.md':
        'iOS 实现交付说明（脚手架/本地域/BLE/MQTT 上传/报警静音；测试与证据索引）',
    'evidence/ios_local_data_20261202/check_swift_syntax.py':
        'Swift tree-sitter 结构检查：新增报警/管线源文件与测试目标（69 文件）',
    'evidence/ios_local_data_20261202/run_mac_build_and_tests.py':
        'Mac 构建/测试运行器：swift test + Debug/clean 构建 + 产物检查（新增报警符号与 alarm.wav）',
}

new_entries = {
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEvaluator.swift':
        '报警判定：严格 >65℃ 紧急、阈值严格比较、5/10/15 分钟下降窗口最新样本、文案优先级',
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEpisodeTracker.swift':
        '普通报警 episode 去重：key/900s floor/24h 过期/守护关闭不消费/显式清除保留 floor/紧急排除',
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEpisodeStore.swift':
        'episode 持久化：损坏/过期清理、最多 9 台淘汰最旧、守护边界只清 key/alarmed',
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmNotification.swift':
        '报警通知文案：identifier=devId、[设备名] 报警、正文含设备名、category/动作标识',
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmSilenceController.swift':
        '报警副作用状态机与唯一静音入口：音频/震动/通知端口、开关/紧急、幂等静音、并发安全快照',
    'ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Reading/ReadingProcessingPipeline.swift':
        '读数管线：基准→判定→卡片报警→alarm_events→门控入库→上传入队→卡片读数→普通副作用；串行化',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEvaluatorTests.swift':
        '报警判定边界测试（紧急 65.0/65.1、阈值、窗口上下界/最新样本、AND/严格大于、文案）',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEpisodeTrackerTests.swift':
        'episode 去重矩阵（899999/900000/900001、24h、损坏、清除、紧急排除、序列化）',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEpisodeStoreTests.swift':
        'episode 持久化测试（损坏/过期清理、9 台淘汰、边界清除保留 floor）',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmNotificationTests.swift':
        '报警通知文案/回退/category 测试',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmSilenceControllerTests.swift':
        '副作用/静音测试（开关、紧急、幂等、四类来源、全部失败、并发）',
    'ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReadingProcessingPipelineTests.swift':
        '管线顺序/门控/紧急/失败不消费/同 key 一次/并发串行测试',
    'ios/AiShouHu/Platform/Alarm/AlarmController.swift':
        '报警控制器：循环 alarm.wav、1.7s 震动、alarm 通知类别/“停止报警”、统一静音与状态镜像',
    'ios/AiShouHu/Platform/Alarm/WindowTapSilencer.swift':
        '窗口级单击静音（cancelsTouchesInView=false、允许同时识别），不吞按钮/导航/页签',
    'ios/AiShouHu/Resources/alarm.wav':
        '自生成报警循环音（44 144 B，无版权依赖；随包资源）',
    'evidence/ios_alarm_silence_20261203/verification_note.md':
        '报警与静音实现证据：范围、测试矩阵、构建/模拟器/真机状态、NOT EXECUTED、敏感信息边界',
    'evidence/ios_alarm_silence_20261203/evidence_test.yaml':
        'TestEvidence 索引：指向本增量 verification_note.md',
    'evidence/ios_alarm_silence_20261203/patch_alarm_tests.py':
        '可复现修复脚本：报警判定/管线测试参数与断言修正',
    'evidence/ios_alarm_silence_20261203/patch_pbxproj_alarm.py':
        '可复现脚本：pbxproj 注册 AlarmController.swift 与 alarm.wav',
    'evidence/ios_alarm_silence_20261203/patch_local_data_store_alarm.py':
        '可复现脚本：LocalDataStore 报警参数/基准/事件/episode/守护边界',
    'evidence/ios_alarm_silence_20261203/patch_appstate_alarm.py':
        '可复现脚本：AppState 报警控制器与管线依赖接线',
    'evidence/ios_alarm_silence_20261203/patch_homeview_alarm.py':
        '可复现脚本：首页报警横幅、卡片严重级别、详情页真实记录',
    'evidence/ios_alarm_silence_20261203/patch_card_alarm_states.py':
        '可复现脚本：卡片判定状态/静音清理/线程安全快照',
    'evidence/ios_alarm_silence_20261203/patch_pbxproj_window_silencer.py':
        '可复现脚本：pbxproj 注册 WindowTapSilencer.swift',
    'evidence/ios_alarm_silence_20261203/patch_runner_inspection.py':
        '可复现脚本：Mac 产物检查增加报警符号与 alarm.wav',
    'evidence/ios_alarm_silence_20261203/patch_syntax_targets.py':
        '可复现脚本：Swift 结构检查目标扩展到报警文件',
    'evidence/ios_alarm_silence_20261203/patch_docs_alarm.py':
        '可复现脚本：更新 README/实现说明的报警增量章节',
}

paths = []
for line in lines:
    if not line.strip() or line.startswith('#'):
        continue
    paths.append(line.split('|')[0].strip())

bad = [u for u in updates if u not in paths]
assert not bad, bad
bad = [n for n in new_entries if n in paths]
assert not bad, bad

out = []
for line in lines:
    if not line.strip() or line.startswith('#'):
        out.append(line)
        continue
    parts = line.split('|')
    path = parts[0].strip()
    if path in updates:
        out.append(f"{path} | active | {updates[path]}")
    else:
        out.append(line)

for path, purpose in new_entries.items():
    entry = f"{path} | active | {purpose}"
    idx = bisect.bisect_left(paths, path)
    # 插入到已输出列表中对应位置（按原排序）
    insert_at = None
    for i, line in enumerate(out):
        if not line.strip() or line.startswith('#'):
            continue
        if line.split('|')[0].strip() > path:
            insert_at = i
            break
    if insert_at is None:
        insert_at = len(out)
    out.insert(insert_at, entry)
    bisect.insort(paths, path)

p.write_text('\n'.join(out) + '\n', encoding='utf-8', newline='\n')
print('manifest updated, lines=', len(out))
