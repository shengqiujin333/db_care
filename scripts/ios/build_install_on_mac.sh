#!/usr/bin/env bash
# 在 Mac 上用 xcodebuild 构建真机目标、校验签名并（可选）安装到已连接的 iPhone。
# 仅在开发/测试流程中使用；不修改 Mac 系统、网络或权限，不安装额外工具。
#
# 用法（需先执行 sync_to_mac.sh）：
#   DEVELOPMENT_TEAM=XXXXXXXXXX bash scripts/ios/build_install_on_mac.sh
#   INSTALL_DEVICE_UDID=<UDID> DEVELOPMENT_TEAM=XXXXXXXXXX bash scripts/ios/build_install_on_mac.sh
#
# 未提供 DEVELOPMENT_TEAM 时只做工程/scheme/依赖解析检查，不做签名构建，避免用猜测身份签名。
set -euo pipefail

MAC_USER="${MAC_USER:-mac}"
# MAC_HOST 为 DHCP 地址；默认值取 2026-12-02 实测开放 SSH 的 192.168.0.100。
MAC_HOST="${MAC_HOST:-192.168.0.100}"
MAC_PROJECT_DIR="${MAC_PROJECT_DIR:-aishouhu/AIP}"
DERIVED_DATA="${DERIVED_DATA:-${MAC_PROJECT_DIR}/ios/.build/DerivedData}"
INSTALL_DEVICE_UDID="${INSTALL_DEVICE_UDID:-}"
DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"
BUNDLE_ID="${BUNDLE_ID:-com.jinyuni.aishouhu}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new)
REMOTE_PROJECT="${MAC_PROJECT_DIR}/ios/AiShouHu.xcodeproj"

remote_exec() {
  ssh "${SSH_OPTS[@]}" "${MAC_USER}@${MAC_HOST}" "$@"
}

echo "目标：${MAC_USER}@${MAC_HOST}:${REMOTE_PROJECT}"
echo "== 工程可读性：xcodebuild -list =="
remote_exec "cd '${MAC_PROJECT_DIR}/ios' && xcodebuild -list -project AiShouHu.xcodeproj"

echo "== 依赖解析（记录实际解析结果） =="
remote_exec "cd '${MAC_PROJECT_DIR}/ios' && xcodebuild -resolvePackageDependencies -project AiShouHu.xcodeproj -scheme AiShouHu && cat AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"

if [ -z "${DEVELOPMENT_TEAM}" ]; then
  echo "未提供 DEVELOPMENT_TEAM：跳过签名构建与安装。"
  echo "原因：不得用猜测的 Team/证书签名，也不得为通过签名改产物身份。"
  exit 0
fi

echo "== 真机目标构建（Debug, generic/platform=iOS） =="
remote_exec "set -o pipefail; cd '${MAC_PROJECT_DIR}/ios' && xcodebuild build \
  -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath '${DERIVED_DATA}' \
  DEVELOPMENT_TEAM='${DEVELOPMENT_TEAM}' -allowProvisioningUpdates 2>&1 | tee '${DERIVED_DATA}.build.log' | tail -n 40"

APP_PATH="${DERIVED_DATA}/Build/Products/Debug-iphoneos/AiShouHu.app"
echo "== 签名校验：${APP_PATH} =="
remote_exec "codesign -dv --verbose=4 '${APP_PATH}' 2>&1; codesign --verify --deep --strict --verbose=2 '${APP_PATH}'"

if [ -z "${INSTALL_DEVICE_UDID}" ]; then
  echo "未提供 INSTALL_DEVICE_UDID：跳过安装。请先用 xcrun devicectl list devices 确认设备。"
  exit 0
fi

echo "== 设备与安装 =="
remote_exec "xcrun devicectl list devices"
remote_exec "xcrun devicectl device install app --device '${INSTALL_DEVICE_UDID}' '${APP_PATH}'"
remote_exec "xcrun devicectl device process launch --device '${INSTALL_DEVICE_UDID}' '${BUNDLE_ID}'"
echo "安装/启动命令已执行；实际功能验收需独立测试角色在真机完成。"
