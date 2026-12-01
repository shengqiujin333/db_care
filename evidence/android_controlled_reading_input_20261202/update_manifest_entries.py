"""向 file_manifest.txt 插入本项产物与证据条目，并更新两个被修改源码条目的描述。

只做文本插入/替换；插入后逐条核对路径真实存在。
"""
from pathlib import Path

ROOT = Path("D:/mypro/beiwo2/AIP")
MANIFEST = ROOT / "file_manifest.txt"
lines = MANIFEST.read_text(encoding="utf-8").splitlines()

ARTIFACT = "artifacts/android_implementation_controlled_reading_input.md"
artifact_line = (
    ARTIFACT + " | active | Android 实现记录 AA-007 A-4 / APP-CI 测试专用受控读数入口"
    "（工作项 controlled-reading-input/v1：atest 构建类型与仅 src/atest 入口、ATEST_ENABLE/TEST_FEED_READING 契约、"
    "默认关闭与服务重建复位、复用 processTemperatureHumidityData 且 skipCloudUpload=true、非法 extras 不崩溃与非递减键加固、"
    "A-FINAL debug/release 清单与 dex 排除、双包身份 SHA-256、SW-GRD-02/下降/超限/紧急 L1 驱动步骤）"
)

EVID = "evidence/android_controlled_reading_input_20261202/"
evidence_lines = [
    (EVID, "APP-CI（A-TEST 受控读数入口）本项宿主机实现与构建证据目录：clean 构建、单测矩阵、APK 身份、A-FINAL 清单/dex 排除、源码静态核查与 CodeGraph 同步；真机安装/注入项交软件测试"),
    (EVID + "10_clean_build_and_tests.log", "clean assembleDebug + assembleAtest + testDebugUnitTest + testAtestUnitTest --offline 原始输出（BUILD SUCCESSFUL in 21s，85 tasks）"),
    (EVID + "11_unit_test_summary.txt", "单测汇总（debug 47 套件 401 项；atest 48 套件 422 项；均 0 失败/0 错误/0 跳过；含 AtestFeedCommandTest 21 项与 AtestExclusionVerificationTest 4 项逐项结果）"),
    (EVID + "12_kotlin_warnings.txt", "去重 10 条 Kotlin 告警（全部既有文件；src/atest、src/testAtest 0 条）"),
    (EVID + "13_release_build.log", "assembleRelease 原始输出（BUILD SUCCESSFUL in 9s；离线缺 lint 工件而排除 lint-vital，属既有环境限制）"),
    (EVID + "20_apk_identity.txt", "A-FINAL debug/release 与 A-TEST 的大小、SHA-256、applicationId、versionCode/Name、minSdk/targetSdk"),
    (EVID + "21_badging_debug.txt", "A-FINAL debug aapt badging 原始输出"),
    (EVID + "21a_badging_atest.txt", "A-TEST aapt badging 原始输出（1.9-atest、同 applicationId）"),
    (EVID + "21b_badging_release.txt", "A-FINAL release aapt badging 原始输出"),
    (EVID + "22_dex_markers.txt", "三包 classes*.dex 字节扫描：A-FINAL 无 atest 包/类/action；A-TEST 含 TestFeedReceiver/AtestFeedCommand/atest.ENABLE/atest.FEED"),
    (EVID + "23_manifest_debug.txt", "A-FINAL debug 合并清单 xmltree 原始输出"),
    (EVID + "23a_manifest_atest.txt", "A-TEST 合并清单 xmltree 原始输出（含测试接收器）"),
    (EVID + "23b_manifest_release.txt", "A-FINAL release 合并清单 xmltree 原始输出"),
    (EVID + "23c_manifest_summary.txt", "清单摘要：debug/release receiver 9 且 atest 标记 0；atest receiver 10、含 TestFeedReceiver"),
    (EVID + "23d_manifest_components.txt", "三包 receiver 组件明细与 atest 标记行（确认导出接收器只在 A-TEST）"),
    (EVID + "24_permission_diff.txt", "权限集合差异：atest/release 相对 debug 均为空；debug 22 项清单"),
    (EVID + "25_apksigner_verify.txt", "三包 apksigner verify --print-certs（同一 Android Debug 证书 773e4e…9255）"),
    (EVID + "30_static_checks.txt", "源码静态核查：构建标记分布、main 无 atest 引用、入口只在 src/atest、生产调用点 2 处均不传 skipCloudUpload、上传门控/服务访问器/接收器边界与不崩溃兜底"),
    (EVID + "31_source_changes.txt", "源码基线提交 4b947f7、git status 与 diffstat"),
    (EVID + "31_source_changes.patch", "本轮源码补丁（接收器加固 + 新增生产调用点静态核查单测）"),
    (EVID + "32_codegraph_sync.txt", "codegraph sync（2 文件/63 nodes）与 TestFeedReceiver/AtestFeedCommand 定向查询结果"),
    (EVID + "collect_apk_evidence.py", "只读脚本：采集三包身份、badging、清单 xmltree、dex 标记、签名与权限差异"),
    (EVID + "collect_source_evidence.py", "只读脚本：从 JUnit XML/构建日志/源码生成单测汇总、告警与静态核查"),
    (EVID + "inspect_manifests.py", "只读脚本：从 xmltree 提取 receiver 组件与 atest 标记"),
    (EVID + "test_evidence.md", "本项 Android 测试证据：宿主机执行结果、验收项对照、NOT_EXECUTED 真机项与边界"),
]
evidence_lines = [f"{p} | active | {d}" for p, d in evidence_lines]


def insert_before(lines, marker, new_lines):
    for i, line in enumerate(lines):
        if line.startswith(marker):
            return lines[:i] + new_lines + lines[i:]
    raise SystemExit(f"marker not found: {marker}")


# 1) 产物条目：放在 Android 实现记录条目之后（按清单现有分段）
existing_artifact = [i for i, l in enumerate(lines) if l.startswith("artifacts/android_implementation_alarm_stop.md")]
if existing_artifact:
    lines.insert(existing_artifact[-1] + 1, artifact_line)
else:
    lines = insert_before(lines, "artifacts/android_implementation.md", [artifact_line])

# 2) 证据条目：按字母序放在 android_fix_20261110 之前
lines = insert_before(lines, "evidence/android_fix_20261110/", evidence_lines)

# 3) 更新被修改源码描述
for i, line in enumerate(lines):
    if line.startswith("dengbei_care/app/src/atest/java/com/jinyuni/dengbei_care/atest/TestFeedReceiver.kt |"):
        lines[i] = line.rstrip() + "；本轮加固：onReceive 异常兜底 + extras 类型不匹配 reason=bad_extra_type、非递减记录使用规范化 dev_id"
    if line.startswith("dengbei_care/app/src/testAtest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommandTest.kt |"):
        lines[i] = line.replace("宿主矩阵 20 项", "宿主矩阵 21 项").rstrip() + "；新增生产调用点 skipCloudUpload 静态核查"

MANIFEST.write_text("\n".join(lines) + "\n", encoding="utf-8")

# 4) 逐条核对新增/更新条目路径存在
missing = []
for line in [artifact_line] + evidence_lines:
    path = line.split(" | ")[0]
    target = ROOT / path
    if not target.exists():
        missing.append(path)
print("missing:", missing)
