#!/usr/bin/env python3
"""生成 A-4 本轮变更清单（base commit、git status、源码 sha256/大小）。只读。"""
import hashlib
import os
import subprocess

REPO = "D:/mypro/beiwo2/AIP"
OUT = os.path.join(REPO, "evidence/android_alarm_episode_a4_20261202/27_source_changes.txt")

FILES = [
    "dengbei_care/app/build.gradle.kts",
    "dengbei_care/app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt",
    "dengbei_care/app/src/atest/AndroidManifest.xml",
    "dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommand.kt",
    "dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/TestFeedReceiver.kt",
    "dengbei_care/app/src/test/java/com/jinyuni/dengbei_care/verification/AtestExclusionVerificationTest.kt",
    "dengbei_care/app/src/testAtest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommandTest.kt",
]


def run(args):
    return subprocess.run(args, cwd=REPO, capture_output=True, text=True).stdout.rstrip()


lines = [
    "# A-4（APP-CI 受控读数入口）本轮工作区变更",
    "# 基线提交（本轮修改前）：" + run(["git", "log", "-1", "--format=%H %ad %s", "--date=iso"]),
    "# 说明：能力提交由 Runtime 在接收 CapabilityOutcome 后创建；以下 sha256 对应本次构建所用工作区内容。",
    "",
    "== git status --short ==",
    run(["git", "status", "--short"]),
    "",
    "== 变更/新增源码 sha256 与大小 ==",
]
for rel in FILES:
    p = os.path.join(REPO, rel)
    digest = hashlib.sha256(open(p, "rb").read()).hexdigest()
    lines.append(f"{digest}  {os.path.getsize(p)} bytes  {rel}")

text = "\n".join(lines) + "\n"
open(OUT, "w", encoding="utf-8").write(text)
print(text)
