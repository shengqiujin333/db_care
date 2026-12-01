import os, re

repo = r"D:/mypro/beiwo2/AIP"
dir_rel = "evidence/sw_alarm_episode_d2_a4_20261202"
abs_dir = os.path.join(repo, dir_rel)
manifest = os.path.join(repo, "file_manifest.txt")

existing = open(manifest, encoding="utf-8").read()

def purpose(name):
    table = {
        "00_device_props.txt": "设备型号/Android 版本/API 级别",
        "01_dumpsys_package_before.txt": "安装 A-TEST 前设备包信息",
        "02_dumpsys_after_install.txt": "安装 A-TEST 后包信息（1.9-atest / lastUpdateTime）",
        "03_prefs_list.txt": "App shared_prefs 目录列表",
        "04_prefs_before.txt": "会话前 MyPrefs（网关/阈值/开关/既有 episode 状态）",
        "10_ui_home_start.xml": "首页 UI 树（守护运行、按钮“停止”）",
        "11_logcat_after_launch.txt": "启动 App 后日志",
        "12_services_after_launch.txt": "MqtttService 前台运行状态",
        "13_logcat_first_inject.txt": "首次 A-TEST 注入与首次普通副作用日志",
        "14_vibrator_after_fire1.txt": "首次副作用震动状态",
        "15_audio_after_fire1.txt": "首次副作用音频播放器状态",
        "16_notification_after_fire1.txt": "首次副作用通知状态",
        "17_logcat_after_blank_tap.txt": "空白区域静音后的 App 日志",
        "18_vibrator_after_silence.txt": "静音后震动状态（mCurrentVibration=null）",
        "20_rep01_loop_control.txt": "首轮同值注入控制记录（因自然读数插入而中止）",
        "21_rep01_round_2.app.log": "首轮第 2 次注入 App 日志（含值变化/floor 对照）",
        "21_rep01_round_2.sys.log": "首轮第 2 次注入系统通知日志",
        "22_app_log_loop_stop.txt": "首轮中止时 App 日志",
        "23_app_log_pre_rep01.txt": "SW-REP-01 窗口开始前 App 日志",
        "24_app_log_k1_fire.txt": "K1（真实缓存 key 206|355）首副作用日志",
        "24_k1_vibrator.txt": "K1 震动状态",
        "24_k1_audio.txt": "K1 音频播放器状态",
        "24_k1_notification.txt": "K1 通知状态",
        "24b_app_log_after_k1_silence.txt": "K1 空白静音后日志（守护保持运行）",
        "25_rep01_loop2_control.txt": "同 key 7 次注入控制记录与时间戳",
        "31_host_unit_test_summary.txt": "宿主两变体 JUnit 汇总（358/378 全通过）",
        "32_badging_afinal.txt": "A-FINAL（实现构建）badging 身份",
        "33_badging_atest.txt": "A-TEST badging 身份（1.9-atest）",
        "34_manifest_xmltree_afinal.txt": "A-FINAL（实现构建）清单组件树",
        "35_manifest_xmltree_atest.txt": "A-TEST 清单组件树（含 TestFeedReceiver）",
        "36_dex_markers_afinal.txt": "A-FINAL（实现构建）dex 标记扫描",
        "37_dex_markers_atest.txt": "A-TEST dex 标记扫描",
        "38_clean_assembleDebug.log": "独立 clean assembleDebug 原始输出（BUILD SUCCESSFUL，10 条既有告警）",
        "40_logcat_guard_stop.txt": "停止守护日志（clearEpisodes 与真实 BLE 读数）",
        "40a_vibrator_guard_stop.txt": "停止守护时震动状态",
        "41_logcat_guardoff_y.txt": "守护关闭期间注入新值 y 的日志（GUARD_OFF）",
        "41a_vibrator_guardoff_y.txt": "守护关闭注入后震动状态（null）",
        "41b_notification_guardoff_y.txt": "守护关闭注入后通知状态",
        "41c_sys_notification_guardoff_y.txt": "守护关闭注入期间系统通知尝试（无新增）",
        "42_logcat_guard_restart.txt": "重启守护日志（clearEpisodes，保留 lastSideEffectAt）",
        "43_logcat_after_restart_y_fire.txt": "重启守护后注入 y 的 FIRE 日志",
        "43a_vibrator_after_restart_y.txt": "重启后 FIRE 的震动状态",
        "43b_audio_after_restart_y.txt": "重启后 FIRE 的音频状态",
        "43c_sys_notification_after_restart_y.txt": "重启后 FIRE 的通知尝试",
        "44_logcat_y_repeat.txt": "同值再次注入日志（EPISODE_ALREADY_ALARMED）",
        "44a_vibrator_y_repeat.txt": "同值重复注入后震动状态（null）",
        "44b_sys_notification_y_repeat.txt": "同值重复注入期间系统通知尝试（无新增）",
        "50_services_after_relaunch.txt": "进程重启后服务恢复状态",
        "51_logcat_after_relaunch.txt": "进程重启后 App 日志（无 clearEpisodes）",
        "52_logcat_rep03_samekey.txt": "进程重启后同 key 注入日志（持久化生效）",
        "52a_vibrator_rep03.txt": "REP-03 注入后震动状态（null）",
        "52b_sys_notification_rep03.txt": "REP-03 注入期间系统通知尝试（无新增）",
        "53_logcat_emergency1.txt": "首次紧急注入（66.0/55.0）App 日志",
        "53a_vibrator_emergency1.txt": "首次紧急注入震动状态",
        "53b_sys_notification_emergency1.txt": "首次紧急注入通知尝试",
        "54_logcat_emergency2.txt": "第二次紧急注入 App 日志",
        "54a_vibrator_emergency2.txt": "第二次紧急注入震动状态",
        "54b_sys_notification_emergency2.txt": "第二次紧急注入通知尝试",
        "60_dumpsys_afinal_restored.txt": "恢复 A-FINAL 后安装包信息（无 atest 组件）",
        "61_logcat_afinal_start.txt": "A-FINAL 正式包启动日志",
        "62_full_logcat_buffer_after_restore.txt": "恢复正式包时完整 logcat 缓冲（含环境异常定位）",
        "capture.py": "测试脚本：运行子进程并保存 stdout/stderr",
        "db_final.sqlite": "测试结束时 App SQLite 快照（alarm_events 逐次记录）",
        "db_final.sqlite-journal": "SQLite 快照对应 journal",
        "pull_and_query_db.py": "测试脚本：通过 run-as 拉取数据库并查询 alarm_events",
        "rep01_loop.sh": "测试脚本：首轮同值注入循环（已中止）",
        "rep01_samekey_loop.sh": "测试脚本：SW-REP-01 同 key 180 s 注入循环",
        "run_clean_build.py": "测试脚本：独立 clean assembleDebug 并保存输出",
        "scan_apk_markers.py": "测试脚本：扫描 APK dex/清单测试入口与 D2 标记",
        "summarize_junit.py": "测试脚本：汇总 JUnit XML 套件/用例结果",
        "test_report.md": "D2 + A-4 真机复测 TestEvidence（TEST_PASS）",
    }
    if name in table:
        return table[name]
    m = re.match(r"26_rep01_loop2_round_(\d+)\.(app|sys|vibrator)\.(log|txt)", name)
    if m:
        kind = {"app": "App 日志", "sys": "系统通知日志", "vibrator": "震动状态"}[m.group(2)]
        return f"SW-REP-01 同 key 第 {m.group(1)} 轮{kind}"
    m = re.match(r"21_rep01_round_2\.(app|sys)\.log", name)
    if m:
        return None
    return None

lines = [f"{dir_rel}/ | active | D2 普通报警 episode 去重 + AA-007 A-4 受控读数入口真机复测证据目录（A-TEST 9820de5d…、A-FINAL clean ca25b325…；SW-REP-01/GRD-02/REP-03 通过）"]
for name in sorted(os.listdir(abs_dir)):
    if not os.path.isfile(os.path.join(abs_dir, name)):
        continue
    p = purpose(name)
    if p is None:
        p = "测试证据"
    rel = f"{dir_rel}/{name}"
    if rel in existing:
        continue
    lines.append(f"{rel} | active | {p}")

with open(manifest, "a", encoding="utf-8", newline="\n") as fh:
    fh.write("\n".join(lines) + "\n")

print("appended", len(lines), "entries")
