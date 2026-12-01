#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Append this verification round's evidence entries to file_manifest.txt."""
import os

REPO = r"D:/mypro/beiwo2/AIP"
DIR = "evidence/android_controlled_reading_input_verify_20261202"
entries = [
    (DIR + "/", "active", "APP-CI（A-TEST 受控读数入口）软件测试独立验证原始证据目录：当前提交宿主机复跑、A-FINAL 排除、真机 A-TEST 安装/启用/校验矩阵/SW-GRD-02/下降/超限/紧急、设备本地库与 UI、A-FINAL 重装与设备实际 base.apk 回读"),
    (DIR + "/test_report.md", "active", "本轮软件验证 TestEvidence 正文：结果 TEST_PASS（App 读取级 L1/L2a）、验收对照、逐项证据、局限与未执行披露"),
    (DIR + "/00_baseline.txt", "active", "起始源码提交 7d2943e 与工作区状态"),
    (DIR + "/01_device_sdk.txt", "active", "Redmi 8A / API 29 设备身份"),
    (DIR + "/02_package_before_install.txt", "active", "安装 A-TEST 前设备包状态（1.9-atest 旧版）"),
    (DIR + "/03_prefs_before_install.txt", "active", "安装前 MyPrefs 快照（参数、绑定 6A002C00、守护 stopped、episode）"),
    (DIR + "/05_db_before.sqlite", "active", "安装前本地库只读快照"),
    (DIR + "/10_host_clean_build.log", "active", "clean assembleDebug/assembleAtest + 两套单测原始输出（BUILD SUCCESSFUL 19s）"),
    (DIR + "/11_unit_test_summary.txt", "active", "单测汇总：debug 47 套件 401 项、atest 48 套件 422 项，全部 0 失败/错误/跳过"),
    (DIR + "/12_kotlin_warnings.txt", "active", "去重 10 条既有文件告警；src/atest 与 src/testAtest 0 条"),
    (DIR + "/13_release_build.log", "active", "assembleRelease 原始输出（BUILD SUCCESSFUL 10s；离线 lint 排除）"),
    (DIR + "/20_apk_identity.txt", "active", "本次构建 A-FINAL debug/release 与 A-TEST 的大小、SHA-256、版本、sdk、签名"),
    (DIR + "/21_badging_debug.txt", "active", "A-FINAL debug aapt badging 原始输出"),
    (DIR + "/21a_badging_atest.txt", "active", "A-TEST aapt badging 原始输出（1.9-atest、同 applicationId）"),
    (DIR + "/21b_badging_release.txt", "active", "A-FINAL release aapt badging 原始输出"),
    (DIR + "/22_dex_markers.txt", "active", "三包 classes*.dex 字节扫描：A-FINAL 无 atest 包/类/action，A-TEST 含 TestFeedReceiver 与两个 action"),
    (DIR + "/23_manifest_summary.txt", "active", "三包清单 receiver 汇总与 atest 命中数"),
    (DIR + "/23x_manifest_receivers_detail.txt", "active", "三包 receiver 明细（A-FINAL 9 个；A-TEST 10 个含 TestFeedReceiver）"),
    (DIR + "/24_permission_diff.txt", "active", "权限差异：release/atest 相对 debug 均为空"),
    (DIR + "/30_static_checks.txt", "active", "源码静态核查：main 隔离、入口只在 src/atest、生产调用点不传 skipCloudUpload、上传门控、atest 调用点 true、构建配置"),
    (DIR + "/33_buildconfig_values.txt", "active", "debug/atest/release BuildConfig 值（ATEST_INGEST false/true、1.9-atest）"),
    (DIR + "/20_b_not_enabled.txt", "active", "未 ATEST_ENABLE 前 FEED 广播回执"),
    (DIR + "/20_l_not_enabled.txt", "active", "未 ATEST_ENABLE 前拒绝日志（reason=not_enabled）"),
    (DIR + "/21_validation_matrix_summary.txt", "active", "真机输入校验矩阵 19 步命令、回执与 AtestFeed 日志汇总"),
    (DIR + "/22_reset_and_boundaries_summary.txt", "active", "时间/范围边界与进程/服务复位尝试汇总"),
    (DIR + "/23_l_feed_service_not_running.txt", "active", "服务未运行时的拒绝日志（reason=service_not_running）"),
    (DIR + "/24_services_before_functional.txt", "active", "功能测试前 MqtttService 前台运行状态"),
    (DIR + "/25_l_enable_functional.txt", "active", "功能测试前 ATEST_ENABLE ok 原始日志"),
    (DIR + "/31_l_drop.txt", "active", "下降注入：accept、DROP/FIRE episode 原始 logcat"),
    (DIR + "/31_db_after_drop.sqlite", "active", "下降注入后本地库快照（含 34.5/60 与 31.0/55 行、drop 报警行）"),
    (DIR + "/31_prefs_after_drop.txt", "active", "下降注入后 episode prefs（DROP|310|550, alarmed=0）"),
    (DIR + "/32_l_threshold.txt", "active", "超限注入：accept、THRESHOLD/FIRE episode 原始 logcat"),
    (DIR + "/32_db_after_threshold.sqlite", "active", "超限注入后本地库快照"),
    (DIR + "/33_l_emergency.txt", "active", "紧急注入：accept、响铃/通知审计原始 logcat"),
    (DIR + "/33_notification_after_emergency.txt", "active", "紧急注入后 dumpsys notification（alarm_channel 与投递后系统状态）"),
    (DIR + "/33b_l_after_tap_silence.txt", "active", "点击触发 AlarmSilencer 停止铃/震动的原始日志"),
    (DIR + "/34_ui_after_emergency.xml", "active", "详情页 UI 树（70.0°C/50%，高温）"),
    (DIR + "/35_prefs_guard_off.txt", "active", "SW-GRD-02 停止守护后 prefs（measure_state=starting，episode 清空、floor 保留）"),
    (DIR + "/36_l_y_guard_off.txt", "active", "守护关闭期 y≠x 注入：GUARD_OFF 原始日志"),
    (DIR + "/36_floor_check.txt", "active", "900 s floor 计算（elapsed=7,506,042 ms）"),
    (DIR + "/37_prefs_guard_on_again.txt", "active", "重启守护后 prefs（stopping、episode key 清空）"),
    (DIR + "/38_l_y_guard_on.txt", "active", "重启守护后消费 y：FIRE 原始日志"),
    (DIR + "/39_l_y_again.txt", "active", "同 key 再注入的实际结果（开关 0/0 未消耗，仍 FIRE）"),
    (DIR + "/40_db_after_all.sqlite", "active", "全部注入后本地库快照"),
    (DIR + "/40_db_after_all_query.txt", "active", "本地库查询：注入读数行、drop/threshold/emergency 报警行、pending_uploads=0"),
    (DIR + "/41_ui_home_after_y.xml", "active", "首页卡片 UI 树（37.0°C/60%，警告，守护停止按钮）"),
    (DIR + "/42_prefs_after_tests.txt", "active", "测试后 prefs（守护恢复停止；参数与绑定未改）"),
    (DIR + "/43_install_identity_atest.json", "active", "A-TEST 真机安装身份回读（1.9-atest、SHA-256 8f94aa71…）"),
    (DIR + "/43_install_verify_atest.txt", "active", "A-TEST 安装后 dumpsys package 原始输出"),
    (DIR + "/44_install_identity_afinal_debug.json", "active", "A-FINAL debug 重装身份回读（1.9、SHA-256 cd8c1d49…）"),
    (DIR + "/44_install_verify_afinal_debug.txt", "active", "A-FINAL 重装后 dumpsys package 原始输出"),
    (DIR + "/50_package_after_afinal_install.txt", "active", "A-FINAL 设备包状态（1.9、无 TestFeedReceiver 命中）"),
    (DIR + "/51_l_afinal_broadcast_attempt.txt", "active", "A-FINAL 上向测试入口广播后的 logcat（无 AtestFeed 行）"),
    (DIR + "/53_device_base_afinal.apk", "active", "从设备 /data/app 拉回的 A-FINAL base.apk（SHA-256 与宿主机一致）"),
    (DIR + "/54_device_afinal_apk_scan.txt", "active", "设备实际 A-FINAL APK 的 badging/清单/dex/签名扫描（无测试入口）"),
    (DIR + "/55_l_after_afinal_launch.txt", "active", "A-FINAL 启动后 logcat（无 FATAL/ANR）"),
    (DIR + "/56_runas_stopservice_afinal.txt", "active", "服务停止尝试：shell/run-as 被 not exported 与 MIUI 跨用户权限拒绝的原始错误"),
    (DIR + "/56b_runas_stopservice_user0.txt", "active", "服务停止尝试（--user 0）被 MIUI INTERACT_ACROSS_USERS 拒绝的原始错误"),
    (DIR + "/collect_host_evidence.py", "active", "宿主机证据采集脚本（单测汇总/APK 身份/清单/dex/静态核查）"),
    (DIR + "/run_validation_matrix.sh", "active", "真机输入校验矩阵执行脚本（可复跑）"),
    (DIR + "/run_reset_boundary_checks.sh", "active", "真机时间/范围边界与复位检查执行脚本（可复跑）"),
    (DIR + "/query_db.py", "active", "拉取后的本地库只读查询脚本"),
    (DIR + "/scan_pulled_afinal.py", "active", "设备实际 A-FINAL APK 的排除扫描脚本"),
    (DIR + "/update_manifest_entries.py", "active", "本轮证据文件清单登记脚本（只追加 file_manifest.txt 条目）"),
]

manifest = os.path.join(REPO, "file_manifest.txt")
existing = set()
with open(manifest, encoding="utf-8") as f:
    for ln in f:
        existing.add(ln.split("|")[0].strip())

missing = [p for p, _, _ in entries if not p.endswith("/") and not os.path.isfile(os.path.join(REPO, p))]
if missing:
    print("MISSING FILES:", missing)
    raise SystemExit(1)

added = []
with open(manifest, "a", encoding="utf-8", newline="\n") as f:
    for path, status, purpose in entries:
        key = path.rstrip("/") if path.endswith("/") else path
        if key in existing or path in existing:
            continue
        f.write(f"{path} | {status} | {purpose}\n")
        added.append(path)
print("added", len(added), "entries")
for a in added:
    print(" ", a)
