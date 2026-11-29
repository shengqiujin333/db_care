import AiShouHuCore
import SwiftUI

/// 传感器列表（基线壳）：按 name → id 展示已保存设备，容量上限 9 台。
/// 增删改、扫码与容量校验由后续增量接入；此处只读，不显示任何读数或占位 0。
struct SensorListView: View {
    @EnvironmentObject private var appState: AppState

    private var devices: [PreferencesStore.DeviceSummary] {
        return appState.preferences.devices()
    }

    var body: some View {
        List {
            if devices.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: BrandMetrics.spacingSM) {
                        Text("还没有传感器")
                            .font(BrandFont.title)
                            .foregroundColor(BrandPalette.onSurface)
                        Text("添加传感器需要 8 位设备编码与别称；注册与扫码入口将在后续增量接入。")
                            .font(BrandFont.body)
                            .foregroundColor(BrandPalette.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, BrandMetrics.spacingSM)
                }
            } else {
                Section(
                    header: Text("已保存的 ID"),
                    footer: Text("按别称 → 编码排序，最多 \(GatewayCapacity.maxBoundDevices) 台；删除与批量删除将在后续增量接入。")
                ) {
                    ForEach(devices) { device in
                        HStack {
                            VStack(alignment: .leading, spacing: BrandMetrics.spacingXS) {
                                Text(device.displayName)
                                    .font(BrandFont.body)
                                    .foregroundColor(BrandPalette.onSurface)
                                Text(device.sensorId)
                                    .font(BrandFont.caption)
                                    .foregroundColor(BrandPalette.onSurfaceVariant)
                            }
                            Spacer()
                            Text("--")
                                .font(BrandFont.body)
                                .foregroundColor(BrandPalette.onSurfaceVariant)
                        }
                    }
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("传感器列表", displayMode: .inline)
    }
}
