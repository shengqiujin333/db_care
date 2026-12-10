from pathlib import Path

p = Path('ios/AiShouHu/Features/Home/HomeView.swift')
t = p.read_text(encoding='utf-8')

old = 'NavigationLink(destination: DeviceDetailPlaceholderView(device: device, reading: readings[device.sensorId])) {'
new = 'NavigationLink(destination: DeviceDetailView(device: device)) {'
assert old in t
t = t.replace(old, new, 1)

old = """                    metric(value: humidityText, unit: "%RH")
                    Spacer()
                }
                if let message = alarmMessage, effectiveSeverity != .normal {
"""
new = """                    metric(value: humidityText, unit: "%RH")
                    Spacer()
                }
                TemperatureSparkline(
                    sensorId: sensorId,
                    refreshKey: reading?.receivedAtUnixSeconds ?? 0
                )
                .frame(height: 34)
                if let message = alarmMessage, effectiveSeverity != .normal {
"""
assert old in t
t = t.replace(old, new, 1)

old = """        return "最近接收 " + receivedAtText(reading.receivedAtUnixSeconds) + " · 按条件上报，可能长时间无数据"
    }
"""
new = """        return "最近读取 " + relativeText(reading.receivedAtUnixSeconds) + " · 按条件上报，可能长时间无数据"
    }

    private func relativeText(_ unixSeconds: Int64) -> String {
        let seconds = max(0, Int64(Date().timeIntervalSince1970) - unixSeconds)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\\(seconds / 60) 分钟前" }
        if seconds < 86400 { return "\\(seconds / 3600) 小时前" }
        return "\\(seconds / 86400) 天前"
    }
"""
assert old in t
t = t.replace(old, new, 1)

marker = "/// 详情页在基线阶段只保证可达与明确的空态，不绘制伪造图表数据。"
index = t.find(marker)
assert index > 0
t = t[:index].rstrip() + "\n"

p.write_text(t, encoding='utf-8', newline='\n')
print('HomeView patched')
