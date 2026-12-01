#!/usr/bin/env python3
"""核对本次新增到 file_manifest.txt 的路径是否真实存在（仓库内无 check_file_manifest.py）。"""
import os

REPO = "D:/mypro/beiwo2/AIP"
PATHS = [
    "artifacts/android_implementation_alarm_episode_a4_test_entry.md",
    "dengbei_care/app/src/atest/AndroidManifest.xml",
    "dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommand.kt",
    "dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/TestFeedReceiver.kt",
    "dengbei_care/app/src/test/java/com/jinyuni/dengbei_care/verification/AtestExclusionVerificationTest.kt",
    "dengbei_care/app/src/testAtest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommandTest.kt",
    "evidence/android_alarm_episode_a4_20261202/",
    "evidence/android_alarm_episode_a4_20261202/10_clean_build_and_tests.log",
    "evidence/android_alarm_episode_a4_20261202/11_unit_test_summary.txt",
    "evidence/android_alarm_episode_a4_20261202/12_kotlin_warnings.txt",
    "evidence/android_alarm_episode_a4_20261202/20_sha256.txt",
    "evidence/android_alarm_episode_a4_20261202/21_apk_badging.txt",
    "evidence/android_alarm_episode_a4_20261202/22_dex_markers.txt",
    "evidence/android_alarm_episode_a4_20261202/23_manifest_components.txt",
    "evidence/android_alarm_episode_a4_20261202/23a_manifest_debug.txt",
    "evidence/android_alarm_episode_a4_20261202/23b_manifest_atest.txt",
    "evidence/android_alarm_episode_a4_20261202/24_identity_and_permission_diff.txt",
    "evidence/android_alarm_episode_a4_20261202/25_apksigner_verify.txt",
    "evidence/android_alarm_episode_a4_20261202/26_dex_d2_markers.txt",
    "evidence/android_alarm_episode_a4_20261202/27_source_changes.txt",
    "evidence/android_alarm_episode_a4_20261202/scan_apk_markers.py",
    "evidence/android_alarm_episode_a4_20261202/scan_d2_markers.py",
    "evidence/android_alarm_episode_a4_20261202/diff_badging.py",
    "evidence/android_alarm_episode_a4_20261202/gen_test_summary.py",
    "evidence/android_alarm_episode_a4_20261202/gen_source_changes.py",
    "evidence/android_alarm_episode_a4_20261202/check_manifest_entries.py",
    "evidence/android_alarm_episode_a4_20261202/28_release_dex_markers.txt",
    "evidence/android_alarm_episode_a4_20261202/28a_manifest_release.txt",
    "evidence/android_alarm_episode_a4_20261202/28b_release_manifest_check.txt",
    "evidence/android_alarm_episode_a4_20261202/check_release_manifest.py",
    "evidence/android_alarm_episode_a4_20261202/test_evidence.md",
]

missing = []
for rel in PATHS:
    full = os.path.join(REPO, rel)
    if not os.path.exists(full):
        missing.append(rel)
print(f"checked={len(PATHS)} missing={len(missing)}")
for m in missing:
    print("MISSING", m)

manifest = open(os.path.join(REPO, "file_manifest.txt"), encoding="utf-8").read().splitlines()
listed = {line.split(" | ")[0].strip() for line in manifest if " | " in line and not line.startswith("#")}
for rel in PATHS:
    key = rel if rel.endswith("/") else rel
    if key not in listed:
        print("NOT_IN_MANIFEST", key)
print("manifest lines:", len(manifest))
