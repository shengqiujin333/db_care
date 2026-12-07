from pathlib import Path

p = Path('evidence/ios_alarm_silence_20261203/verification_note.md')
t = p.read_text(encoding='utf-8')

old = """日期：2026-12-04（Mac/设备本地时间）
角色：iOS 工程（实现侧自检；不替代软件测试的独立验收）
"""
new = """日期：2026-12-04（Mac/设备本地时间）
角色：iOS 工程（实现侧自检；不替代软件测试的独立验收）

前置说明：
- 本轮先复核第 4 项 `mqtt-upload/v1` 复验报告：`evidence/ios_mqtt_verify_20261202/test_report.md` 已为 **TEST_PASS**
  （7a7d7f9 FAIL → 6325f3c 修复复验 → 第 3 轮重建/复测），本增量未改动 MQTT/上传代码；
  `IOS-MQTT-01`/`IOS-UPL-01` 仍为人工批准的 **NOT EXECUTED (APPROVED_DEFERRED)**。
- 操作方提供的 Mac 地址 `192.168.0.103:22` 实际是本 Windows 执行机的 Wi-Fi 地址（连接被拒）；
  本轮使用已核验可达的 `192.168.0.100:22`（macOS 15.5 / Xcode 16.4），未把 `.103` 写成可用。
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('note updated')
