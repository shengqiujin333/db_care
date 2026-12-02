#!/usr/bin/env bash
# 在 Mac 上运行 AiShouHuCore 的宿主测试（swift test，不需要 iOS 模拟器）。
# 用法：bash scripts/ios/run_core_tests_on_mac.sh
set -euo pipefail

MAC_USER="${MAC_USER:-mac}"
# MAC_HOST 为 DHCP 地址；默认值取 2026-12-02 实测开放 SSH 的 192.168.0.100。
MAC_HOST="${MAC_HOST:-192.168.0.100}"
MAC_PROJECT_DIR="${MAC_PROJECT_DIR:-aishouhu/AIP}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new)
CORE_DIR="${MAC_PROJECT_DIR}/ios/Packages/AiShouHuCore"

echo "目标：${MAC_USER}@${MAC_HOST}:${CORE_DIR}"
ssh "${SSH_OPTS[@]}" "${MAC_USER}@${MAC_HOST}" \
  "set -e; test -f '${CORE_DIR}/Package.swift' || { echo '远端缺少 Package.swift（先执行 sync_to_mac.sh）' >&2; exit 2; }; cd '${CORE_DIR}'; swift --version; swift test 2>&1"
status=$?
echo "swift test 退出码：${status}"
exit "${status}"
