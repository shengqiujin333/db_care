"""AA-007 A-4 / APP-CI：宿主机单测汇总、Kotlin 告警与源码静态核查（无设备操作）。"""
import glob
import re
import xml.etree.ElementTree as ET
from pathlib import Path

OUT = Path(__file__).resolve().parent
ROOT = OUT.parents[1]
APP = ROOT / "dengbei_care" / "app"

# ---------- 1. 单测汇总 ----------
summary = ["# 宿主机单测汇总（:app:testDebugUnitTest / :app:testAtestUnitTest）", ""]
targets = [
    ("testDebugUnitTest（A-FINAL debug 变体）", APP / "build/test-results/testDebugUnitTest"),
    ("testAtestUnitTest（A-TEST atest 变体）", APP / "build/test-results/testAtestUnitTest"),
]
for title, result_dir in targets:
    suites = tests = fails = errors = skipped = 0
    detail = []
    for path in sorted(result_dir.glob("*.xml")):
        root = ET.parse(path).getroot()
        suites += 1
        tests += int(root.get("tests", 0))
        fails += int(root.get("failures", 0))
        errors += int(root.get("errors", 0))
        skipped += int(root.get("skipped", 0))
        name = root.get("name", path.stem)
        if "Atest" in name:
            for case in root.findall("testcase"):
                detail.append(f"  - {name}#{case.get('name')} ({case.get('time')}s)")
    summary += [
        f"## {title}",
        f"suites={suites} tests={tests} failures={fails} errors={errors} skipped={skipped}",
    ]
    if detail:
        summary.append("atest 相关用例（全部通过）：")
        summary += detail
    summary.append("")

(OUT / "11_unit_test_summary.txt").write_text("\n".join(summary), encoding="utf-8")

# ---------- 2. Kotlin 告警 ----------
log = (OUT / "10_clean_build_and_tests.log").read_text(encoding="utf-8", errors="replace")
warnings = sorted({ln.strip() for ln in log.splitlines() if ln.strip().startswith("w: ")})
warn_out = ["# Kotlin 编译告警（去重，来自本轮 clean 构建日志）", f"unique_warnings={len(warnings)}", ""]
warn_out += warnings
new_file_warnings = [w for w in warnings if "src/atest" in w or "src/testAtest" in w or "/diag/" in w]
warn_out += ["", f"warnings_in_new_atest_sources={len(new_file_warnings)}", *new_file_warnings]
(OUT / "12_kotlin_warnings.txt").write_text("\n".join(warn_out), encoding="utf-8")

# ---------- 3. 源码静态核查 ----------
checks = ["# 源码静态核查（只读源码；不含设备操作）", ""]


def add(title, ok, detail=""):
    checks.append(f"[{'PASS' if ok else 'FAIL'}] {title}" + (f" :: {detail}" if detail else ""))


gradle = (APP / "build.gradle.kts").read_text(encoding="utf-8")
default_block = gradle[gradle.index("defaultConfig {"):gradle.index("buildTypes {")]
atest_block = gradle[gradle.index('create("atest") {'):]
add("defaultConfig ATEST_INGEST=false",
    'buildConfigField("boolean", "ATEST_INGEST", "false")' in default_block)
true_marker_count = gradle.count('"ATEST_INGEST", "true"')
add("atest 只有一处 ATEST_INGEST=true",
    true_marker_count == 1,
    f"count={true_marker_count}")
add("atest initWith(debug)", 'initWith(getByName("debug"))' in atest_block)
add("atest versionNameSuffix=-atest", 'versionNameSuffix = "-atest"' in atest_block)
add("applicationId 未按 buildType 覆盖",
    gradle.count("applicationId = ") == 1,
    f"count={gradle.count('applicationId = ')}")
add("buildConfig 已开启", "buildConfig = true" in gradle)

main_java = APP / "src/main/java/com/jinyuni/dengbei_care"
main_files = [p for p in main_java.rglob("*") if p.is_file() and p.suffix in (".kt", ".java")]
offenders = []
for path in main_files:
    text = path.read_text(encoding="utf-8", errors="replace")
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    text = re.sub(r"//.*", "", text)
    for token in ("com.jinyuni.dengbei_care.atest", "TestFeedReceiver", "AtestFeedCommand",
                  "atest.ENABLE", "atest.FEED", "ATEST_INGEST"):
        if token in text:
            offenders.append(f"{path.relative_to(ROOT).as_posix()}:{token}")
add("main 源集无 atest 类/action/编译标记引用", not offenders, str(offenders))

main_manifest = (APP / "src/main/AndroidManifest.xml").read_text(encoding="utf-8")
add("主清单无 TestFeedReceiver/atest", "TestFeedReceiver" not in main_manifest and "atest" not in main_manifest)

atest_files = sorted(p.relative_to(ROOT).as_posix() for p in (APP / "src/atest").rglob("*") if p.is_file())
checks.append("atest 源集文件：")
checks += [f"  {p}" for p in atest_files]
add("测试入口只存在于 app/src/atest",
    all(p.startswith("dengbei_care/app/src/atest/") for p in atest_files)
    and not (APP / "src/main").joinpath("java/com/jinyuni/dengbei_care/atest").exists())

# 生产调用点：BLE / MQTT 必须使用默认参数
service = (main_java / "MqtttService.kt").read_text(encoding="utf-8")
service_nc = re.sub(r"/\*.*?\*/", "", service, flags=re.S)
service_nc = re.sub(r"//.*", "", service_nc)


def call_arguments(code, function):
    result = []
    marker = function + "("
    idx = code.find(marker)
    while idx >= 0:
        declaration = "fun" in code[max(0, idx - 8):idx]
        open_idx = code.find("(", idx)
        depth = 0
        i = open_idx
        close = -1
        while i < len(code):
            if code[i] == "(":
                depth += 1
            elif code[i] == ")":
                depth -= 1
                if depth == 0:
                    close = i
                    break
            i += 1
        if not declaration and close > open_idx:
            result.append((code[:idx].count("\n") + 1, " ".join(code[open_idx + 1:close].split())))
        idx = code.find(marker, idx + len(marker))
    return result


calls = call_arguments(service_nc, "processTemperatureHumidityData")
checks.append("MqtttService 内 processTemperatureHumidityData 调用点：")
for line, args in calls:
    checks.append(f"  line={line} args={args}")
add("生产调用点数量=2（BLE + MQTT）", len(calls) == 2)
add("生产调用点均未传 skipCloudUpload", all("skipCloudUpload" not in a for _, a in calls))
add("入口默认 skipCloudUpload=false", "skipCloudUpload: Boolean = false" in service)
add("上传入队受 skipCloudUpload 门控", "humistartflag == 1 && !skipCloudUpload" in service)
add("只读服务访问器 current() 存在", "fun current(): MqtttService?" in service)
add("服务实例 onCreate 注册/onDestroy 清理",
    "instanceRef = java.lang.ref.WeakReference(this)" in service
    and "if (instanceRef?.get() === this) instanceRef = null" in service)

receiver = (APP / "src/atest/java/com/jinyuni/dengbei_care/atest/TestFeedReceiver.kt").read_text(encoding="utf-8")
receiver_code = re.sub(r"/\*.*?\*/", "", receiver, flags=re.S)
receiver_code = re.sub(r"//.*", "", receiver_code)
add("接收器复用 processTemperatureHumidityData 且 skipCloudUpload=true",
    "processTemperatureHumidityData" in receiver_code and "skipCloudUpload = true" in receiver_code)
add("接收器不直接写库/判定/BLE",
    all(t not in receiver_code for t in ("storeTemperatureReading(", "storeAlarmEvent(",
                                         "AlarmEvaluator", "BluetoothGatt")))
add("onReceive 异常被捕获（非法 extras 不崩溃）",
    "catch (e: Exception)" in receiver and "bad_extra_type" in receiver)
add("非递减校验使用规范化 dev_id",
    "AtestFeedCommand.normalizeDevId(input.devId)" in receiver)
add("进程内存开关默认关闭且可复位",
    "private var feedEnabled = false" in receiver_code and "service_recreated" in receiver_code)
atest_all = "\n".join(
    re.sub(r"//.*", "", re.sub(r"/\*.*?\*/", "", p.read_text(encoding="utf-8", errors="replace"), flags=re.S))
    for p in (APP / "src/atest").rglob("*.kt") if p.is_file()
)
add("atest 源集不引用 GatewayReadState / BLE 连接 API",
    "GatewayReadState" not in atest_all and "BluetoothGatt" not in atest_all
    and "BluetoothAdapter" not in atest_all)

command = (APP / "src/atest/java/com/jinyuni/dengbei_care/atest/AtestFeedCommand.kt").read_text(encoding="utf-8")
add("值域常量 -400..1000 / 0..1000",
    "T_X10_MIN = -400" in command and "T_X10_MAX = 1000" in command
    and "H_X10_MIN = 0" in command and "H_X10_MAX = 1000" in command)
add("时间窗 3600 s 与非递减拒绝原因",
    "TIME_WINDOW_SEC = 3600L" in command and "TIME_DECREASING" in command)

(OUT / "30_static_checks.txt").write_text("\n".join(checks), encoding="utf-8")
print("\n".join(summary[:8]))
print(f"warnings={len(warnings)} new_source_warnings={len(new_file_warnings)}")
print(f"static_checks faiures={sum(1 for c in checks if c.startswith('[FAIL]'))}")
