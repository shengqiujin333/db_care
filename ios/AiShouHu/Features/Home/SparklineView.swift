import AiShouHuCore
import SwiftUI

/// 卡片温度 sparkline：最近最多 30 条温度，无坐标/网格，平滑填充。
/// 数据来自 SQLite（真实入库读数）；没有数据时不绘制伪造曲线。
struct TemperatureSparkline: View {
    @EnvironmentObject private var appState: AppState

    let sensorId: String
    let refreshKey: Int64

    @State private var points: [SparklinePoint] = []

    var body: some View {
        GeometryReader { geometry in
            let values = points.map { $0.temperature }
            if values.count >= 2, let minValue = values.min(), let maxValue = values.max() {
                let span = max(0.1, maxValue - minValue)
                ZStack {
                    Path { path in
                        for (index, value) in values.enumerated() {
                            let x = geometry.size.width * CGFloat(index) / CGFloat(max(1, values.count - 1))
                            let y = geometry.size.height - geometry.size.height * CGFloat((value - minValue) / span)
                            if index == 0 {
                                path.move(to: CGPoint(x: x, y: y))
                            } else {
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                        }
                    }
                    .stroke(BrandPalette.primary.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, lineJoin: .round))

                    Path { path in
                        path.move(to: CGPoint(x: 0, y: geometry.size.height))
                        for (index, value) in values.enumerated() {
                            let x = geometry.size.width * CGFloat(index) / CGFloat(max(1, values.count - 1))
                            let y = geometry.size.height - geometry.size.height * CGFloat((value - minValue) / span)
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                        path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                        path.closeSubpath()
                    }
                    .fill(BrandPalette.primary.opacity(0.10))
                }
            } else {
                Color.clear
            }
        }
        .onAppear { load() }
        .onChange(of: refreshKey) { _ in load() }
    }

    private func load() {
        guard let database = appState.localData.database else {
            points = []
            return
        }
        points = database.sparkline(deviceId: sensorId, limit: 30)
    }
}
