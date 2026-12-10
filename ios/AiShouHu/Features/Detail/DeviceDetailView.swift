import AiShouHuCore
import SwiftUI

/// 设备详情：最新读数、规则说明、24 小时双轴图、时间范围校验、最近 24 小时报警。
struct DeviceDetailView: View {
    @EnvironmentObject private var appState: AppState

    let device: DeviceEntry

    @State private var startDate = Date().addingTimeInterval(-24 * 60 * 60)
    @State private var endDate = Date()
    @State private var samples: [TemperatureReading] = []
    @State private var alarms: [AlarmRecord] = []
    @State private var rangeMessage: String?
    @State private var queried = false

    private var reading: GatewayReadingDisplay? {
        return appState.readings.readingsByDevice[device.sensorId]
    }

    private var alarmState: AlarmEvaluation? {
        return appState.readings.alarmStates[device.sensorId]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: BrandMetrics.spacingMD) {
                latestCard
                chartCard
                rulesCard
                alarmsCard
            }
            .padding(.horizontal, BrandMetrics.spacingMD)
            .padding(.vertical, BrandMetrics.spacingSM)
        }
        .background(BrandPalette.surfaceVariant.opacity(0.35).edgesIgnoringSafeArea(.all))
        .navigationBarTitle(device.displayName, displayMode: .inline)
        .onAppear {
            startDate = endDate.addingTimeInterval(-24 * 60 * 60)
            loadAlarms()
            queryRange()
        }
        .onReceive(appState.readings.$readingsByDevice) { _ in
            // 新读数到达时刷新报警列表（不改变已选时间范围）。
            loadAlarms()
        }
    }

    private var latestCard: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                HStack {
                    Text("最新读数")
                        .font(BrandFont.title)
                        .foregroundColor(BrandPalette.onSurface)
                    Spacer()
                    SeverityChip(severity: alarmState?.severity ?? .normal, hasReading: reading != nil)
                }
                if let reading = reading {
                    HStack(alignment: .firstTextBaseline, spacing: BrandMetrics.spacingSM) {
                        Text(reading.temperatureText)
                            .font(BrandFont.headline)
                            .foregroundColor(reading.temperatureCelsius > 35.0 ? BrandPalette.error : BrandPalette.onSurface)
                        Text("℃")
                            .font(BrandFont.caption)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                        if reading.temperatureCelsius > 35.0 {
                            Text("· 高温")
                                .font(BrandFont.caption.weight(.semibold))
                                .foregroundColor(BrandPalette.error)
                        }
                        Text(reading.humidityText)
                            .font(BrandFont.headline)
                            .foregroundColor(BrandPalette.onSurface)
                        Text("%RH")
                            .font(BrandFont.caption)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                    }
                    Text("最近读取 " + relativeText(reading.receivedAtUnixSeconds))
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                } else {
                    Text("最新读数：--")
                        .font(BrandFont.headline)
                        .foregroundColor(BrandPalette.onSurface)
                    Text("尚未收到该设备的读数。按条件上报，可能长时间没有新数据。")
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                if let alarm = alarmState, alarm.severity != .normal {
                    Text(alarm.message)
                        .font(BrandFont.caption.weight(.semibold))
                        .foregroundColor(alarm.severity == .alarm ? BrandPalette.error : BrandPalette.warning)
                }
            }
        }
    }

    private var chartCard: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                Text("温湿度变化图")
                    .font(BrandFont.title)
                    .foregroundColor(BrandPalette.onSurface)

                DatePicker("开始时间", selection: $startDate, displayedComponents: [.date, .hourAndMinute])
                    .font(BrandFont.body)
                DatePicker("结束时间", selection: $endDate, displayedComponents: [.date, .hourAndMinute])
                    .font(BrandFont.body)
                HStack {
                    Button("搜索") { queryRange() }
                        .foregroundColor(BrandPalette.primary)
                    Spacer()
                    Text(UIParityRules.rangeText(startDate) + " ~ " + UIParityRules.rangeText(endDate))
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                }
                if let rangeMessage = rangeMessage {
                    Text(rangeMessage)
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.error)
                }

                if samples.isEmpty {
                    Text(queried ? "该时间范围内没有数据" : "正在读取…")
                        .font(BrandFont.caption)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    DualAxisChartView(samples: samples, start: startDate, end: endDate)
                        .frame(height: 260)
                    HStack(spacing: BrandMetrics.spacingMD) {
                        legend(color: BrandPalette.error, text: "温度 ℃")
                        legend(color: BrandPalette.chartHumidity, text: "湿度 %RH")
                    }
                }
            }
        }
    }

    private var rulesCard: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                Text("上报规则")
                    .font(BrandFont.title)
                    .foregroundColor(BrandPalette.onSurface)
                Text("传感器每 3 分钟采样；升温 > 0.9 ℃ 且无光，或温度 > 35 ℃ 时经网关上报。按条件上报，可能长时间没有新数据。")
                    .font(BrandFont.body)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var alarmsCard: some View {
        BrandCard {
            VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                Text("报警记录")
                    .font(BrandFont.title)
                    .foregroundColor(BrandPalette.onSurface)
                if let notice = appState.localData.storageNotice {
                    Text(notice)
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.warning)
                } else if alarms.isEmpty {
                    Text("最近 24 小时无报警")
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                } else {
                    ForEach(alarms, id: \.id) { record in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.message)
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurface)
                            Text(typeText(record.type) + " · " + timeText(record.time))
                                .font(BrandFont.caption)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                        }
                    }
                }
            }
        }
    }

    private func queryRange() {
        if let error = UIParityRules.detailRangeError(start: startDate, end: endDate) {
            rangeMessage = error
            samples = []
            queried = false
            return
        }
        rangeMessage = nil
        guard let database = appState.localData.database else {
            samples = []
            queried = true
            return
        }
        let from = Int64(startDate.timeIntervalSince1970)
        let to = Int64(endDate.timeIntervalSince1970)
        samples = database.samples(deviceId: device.sensorId, from: from, to: to)
            .sorted { $0.time < $1.time }
        queried = true
    }

    private func loadAlarms() {
        alarms = appState.localData.recentAlarmRecords(deviceId: device.sensorId)
    }

    private func relativeText(_ unixSeconds: Int64) -> String {
        let seconds = max(0, Int64(Date().timeIntervalSince1970) - unixSeconds)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(seconds / 60) 分钟前" }
        if seconds < 86400 { return "\(seconds / 3600) 小时前" }
        return "\(seconds / 86400) 天前"
    }

    private func typeText(_ type: String) -> String {
        switch type {
        case "drop": return "下降报警"
        case "threshold": return "超限报警"
        case "emergency": return "紧急报警"
        default: return type
        }
    }

    private func timeText(_ unixSeconds: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MM-dd HH:mm:ss"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(unixSeconds)))
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
                .font(BrandFont.caption)
                .foregroundColor(BrandPalette.onSurfaceVariant)
        }
    }
}

/// 双 Y 轴图：左温度 -30..70 ℃（红），右湿度 0..100 %RH（青绿），X 轴 HH:mm。
/// 35.0 ℃ 虚线仅为视觉参考，不参与报警判定。
struct DualAxisChartView: View {
    let samples: [TemperatureReading]
    let start: Date
    let end: Date

    var body: some View {
        GeometryReader { geometry in
            let plot = CGRect(
                x: 42,
                y: 12,
                width: max(1, geometry.size.width - 42 - 38),
                height: max(1, geometry.size.height - 12 - 28)
            )
            let from = start.timeIntervalSince1970
            let to = max(end.timeIntervalSince1970, from + 1)

            ZStack(alignment: .topLeading) {
                Path { path in
                    path.addRect(plot)
                }
                .stroke(BrandPalette.surfaceVariant, lineWidth: 1)

                // 35.0 ℃ 参考线
                Path { path in
                    let y = yPosition(temperature: 35, plot: plot)
                    path.move(to: CGPoint(x: plot.minX, y: y))
                    path.addLine(to: CGPoint(x: plot.maxX, y: y))
                }
                .stroke(BrandPalette.warning.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))

                temperaturePath(plot: plot, from: from, to: to)
                    .stroke(BrandPalette.error, lineWidth: 1.5)
                humidityPath(plot: plot, from: from, to: to)
                    .stroke(BrandPalette.chartHumidity, lineWidth: 1.5)

                ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                    Circle()
                        .fill(BrandPalette.error)
                        .frame(width: 4, height: 4)
                        .position(
                            x: xPosition(time: sample.time, plot: plot, from: from, to: to),
                            y: yPosition(temperature: sample.temperature, plot: plot)
                        )
                    Circle()
                        .fill(BrandPalette.chartHumidity)
                        .frame(width: 4, height: 4)
                        .position(
                            x: xPosition(time: sample.time, plot: plot, from: from, to: to),
                            y: yPosition(humidity: sample.humidity, plot: plot)
                        )
                }

                axisLabel("70", x: 4, y: yPosition(temperature: 70, plot: plot) - 7)
                axisLabel("20", x: 4, y: yPosition(temperature: 20, plot: plot) - 7)
                axisLabel("-30", x: 0, y: yPosition(temperature: -30, plot: plot) - 7)
                axisLabel("100", x: plot.maxX + 6, y: yPosition(humidity: 100, plot: plot) - 7)
                axisLabel("50", x: plot.maxX + 6, y: yPosition(humidity: 50, plot: plot) - 7)
                axisLabel("0", x: plot.maxX + 6, y: yPosition(humidity: 0, plot: plot) - 7)

                axisLabel(timeText(start), x: plot.minX, y: plot.maxY + 6)
                axisLabel(timeText(end), x: plot.maxX - 30, y: plot.maxY + 6)

                if let last = samples.last {
                    Text(String(format: "%.1f", last.temperature))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(BrandPalette.error)
                        .position(
                            x: xPosition(time: last.time, plot: plot, from: from, to: to),
                            y: max(plot.minY + 6, yPosition(temperature: last.temperature, plot: plot) - 10)
                        )
                    Text(String(format: "%.0f", last.humidity))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(BrandPalette.chartHumidity)
                        .position(
                            x: xPosition(time: last.time, plot: plot, from: from, to: to),
                            y: min(plot.maxY - 6, yPosition(humidity: last.humidity, plot: plot) + 12)
                        )
                }
            }
        }
    }

    private func temperaturePath(plot: CGRect, from: TimeInterval, to: TimeInterval) -> Path {
        var path = Path()
        for (index, sample) in samples.enumerated() {
            let point = CGPoint(
                x: xPosition(time: sample.time, plot: plot, from: from, to: to),
                y: yPosition(temperature: sample.temperature, plot: plot)
            )
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }

    private func humidityPath(plot: CGRect, from: TimeInterval, to: TimeInterval) -> Path {
        var path = Path()
        for (index, sample) in samples.enumerated() {
            let point = CGPoint(
                x: xPosition(time: sample.time, plot: plot, from: from, to: to),
                y: yPosition(humidity: sample.humidity, plot: plot)
            )
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }

    private func xPosition(time: Int64, plot: CGRect, from: TimeInterval, to: TimeInterval) -> CGFloat {
        let ratio = (Double(time) - from) / max(1, to - from)
        return plot.minX + plot.width * CGFloat(min(1, max(0, ratio)))
    }

    private func yPosition(temperature: Double, plot: CGRect) -> CGFloat {
        let clamped = min(70, max(-30, temperature))
        return plot.maxY - plot.height * CGFloat((clamped + 30) / 100)
    }

    private func yPosition(humidity: Double, plot: CGRect) -> CGFloat {
        let clamped = min(100, max(0, humidity))
        return plot.maxY - plot.height * CGFloat(clamped / 100)
    }

    private func axisLabel(_ text: String, x: CGFloat, y: CGFloat) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundColor(BrandPalette.onSurfaceVariant)
            .position(x: x + 14, y: y + 5)
    }

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
