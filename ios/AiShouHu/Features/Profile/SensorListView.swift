import AiShouHuCore
import SwiftUI

/// 传感器列表：新增 / 删除设备。
/// 校验、排序与 9 台容量上限由 `DeviceBook` 统一负责；删除会清理该设备的
/// `dev_<id>_*` 参数，并让首页卡片立即消失（iOS 明确差异：Android 的
/// `removeDevice` 未接线，卡片会留到重启）。
struct SensorListView: View {
    @EnvironmentObject private var appState: AppState
    @State private var newId = ""
    @State private var newName = ""
    @State private var message: String?
    @State private var messageIsError = false
    @State private var selected = Set<String>()

    private var devices: [DeviceEntry] {
        return appState.localData.devices
    }

    var body: some View {
        List {
            Section(
                header: Text("添加传感器"),
                footer: Text(
                    "编码：8 位十六进制（0-9、A-F）。别称：中文 1-3 字，或英文/数字 1-8 位。最多 \(DeviceBook.maximumDevices) 台。"
                )
            ) {
                TextField("设备编码（8 位 HEX）", text: $newId)
                    .autocapitalization(.allCharacters)
                    .disableAutocorrection(true)
                TextField("别称", text: $newName)
                    .disableAutocorrection(true)
                Button("添加") {
                    addDevice()
                }
                if let message = message {
                    Text(message)
                        .font(BrandFont.caption)
                        .foregroundColor(messageIsError ? BrandPalette.error : BrandPalette.ok)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section(
                header: Text("已保存的 ID"),
                footer: Text(
                    "按别称 → 编码排序，最多 \(DeviceBook.maximumDevices) 台；左滑删除会同时清理该设备的独立参数并立即移除首页卡片。"
                )
            ) {
                Text("已保存 \(devices.count) / \(DeviceBook.maximumDevices) 台")
                    .font(BrandFont.caption)
                    .foregroundColor(BrandPalette.onSurfaceVariant)
                if devices.isEmpty {
                    Text("还没有传感器")
                        .font(BrandFont.body)
                        .foregroundColor(BrandPalette.onSurfaceVariant)
                } else {
                    ForEach(devices) { device in
                        HStack {
                            Image(systemName: selected.contains(device.sensorId) ? "checkmark.square.fill" : "square")
                                .foregroundColor(selected.contains(device.sensorId) ? BrandPalette.primary : BrandPalette.onSurfaceVariant)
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
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if selected.contains(device.sensorId) {
                                selected.remove(device.sensorId)
                            } else {
                                selected.insert(device.sensorId)
                            }
                        }
                    }
                    .onDelete(perform: delete)
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
        .navigationBarTitle("传感器列表", displayMode: .inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("删除选中") { deleteSelected() }
                    .disabled(selected.isEmpty)
            }
        }
        .onAppear {
            selected = selected.filter { id in devices.contains { $0.sensorId == id } }
        }
    }

    private func deleteSelected() {
        let targets = devices.filter { selected.contains($0.sensorId) }
        var removed = 0
        for device in targets where appState.localData.removeDevice(id: device.sensorId) {
            removed += 1
        }
        selected.removeAll()
        if removed > 0 {
            message = "已删除 \(removed) 台设备，并清理其独立参数"
            messageIsError = false
        }
    }

    private func addDevice() {
        let result = appState.localData.addDevice(id: newId, name: newName)
        switch result {
        case .added(let entry):
            newId = ""
            newName = ""
            message = "已添加 \(entry.displayName)（\(entry.sensorId)）"
            messageIsError = false
        case .rejected(let failure):
            message = failure.message
            messageIsError = true
        }
    }

    private func delete(at offsets: IndexSet) {
        let targets = offsets.compactMap { index in
            devices.indices.contains(index) ? devices[index] : nil
        }
        var removed = 0
        for device in targets where appState.localData.removeDevice(id: device.sensorId) {
            removed += 1
        }
        if removed > 0 {
            message = "已删除 \(removed) 台设备，并清理其独立参数"
            messageIsError = false
        }
    }
}
