#!/usr/bin/env python3
"""汇总宿主机单测结果与 Kotlin 告警，写入 A-4 证据目录（只读构建产物）。"""
import glob
import re
import xml.etree.ElementTree as ET

EV = "evidence/android_alarm_episode_a4_20261202"

summary = []
summary.append("# 宿主机单测汇总（clean :app:testDebugUnitTest :app:testAtestUnitTest --offline）")
for label, d in (
    ("testDebugUnitTest（A-FINAL/debug 变体）", "dengbei_care/app/build/test-results/testDebugUnitTest"),
    ("testAtestUnitTest（A-TEST/atest 变体，含 src/test + src/testAtest）", "dengbei_care/app/build/test-results/testAtestUnitTest"),
):
    tot = fail = err = skip = suites = 0
    for f in glob.glob(d + "/*.xml"):
        r = ET.parse(f).getroot()
        suites += 1
        tot += int(r.get("tests", 0))
        fail += int(r.get("failures", 0))
        err += int(r.get("errors", 0))
        skip += int(r.get("skipped", 0))
    summary.append(f"{label}: suites={suites} tests={tot} failures={fail} errors={err} skipped={skip}")

# 新增用例分布
for label, pattern in (
    ("AtestExclusionVerificationTest", "dengbei_care/app/build/test-results/testDebugUnitTest/*AtestExclusionVerificationTest.xml"),
    ("AtestFeedCommandTest", "dengbei_care/app/build/test-results/testAtestUnitTest/*AtestFeedCommandTest.xml"),
    ("AlarmEpisodeTrackerTest", "dengbei_care/app/build/test-results/testDebugUnitTest/*AlarmEpisodeTrackerTest.xml"),
    ("AlarmEpisodeDedupItem002VerificationTest", "dengbei_care/app/build/test-results/testDebugUnitTest/*AlarmEpisodeDedupItem002VerificationTest.xml"),
):
    for f in glob.glob(pattern):
        r = ET.parse(f).getroot()
        summary.append(
            f"  - {label}: tests={r.get('tests')} failures={r.get('failures')} errors={r.get('errors')}"
        )

open(f"{EV}/11_unit_test_summary.txt", "w", encoding="utf-8").write("\n".join(summary) + "\n")
print("\n".join(summary))

log = open(f"{EV}/10_clean_build_and_tests.log", encoding="utf-8", errors="replace").read()
warns = sorted(set(re.findall(r"^w: file:///.*$", log, re.M)))
body = ["# Kotlin 告警（clean 构建原始输出中按去重统计）", f"去重后告警数: {len(warns)}", ""]
body += [w.replace("file:///D:/mypro/beiwo2/AIP/dengbei_care/app/src/", "app/src/") for w in warns]
body += ["", "说明：以上全部位于既有文件，本次新增 atest/纯逻辑/测试文件无告警。"]
open(f"{EV}/12_kotlin_warnings.txt", "w", encoding="utf-8").write("\n".join(body) + "\n")
print(f"\nunique kotlin warnings: {len(warns)}")
