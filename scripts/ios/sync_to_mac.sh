#!/usr/bin/env bash
# 把当前仓库的 iOS 工程与脚本同步到已授权的 Mac。
# 只做传输与身份记录：不创建分支、不在 Mac 上改源码、不写凭据。
# 用法：bash scripts/ios/sync_to_mac.sh
# 可用环境变量：MAC_USER（默认 mac）、MAC_HOST（默认 192.168.0.100）、
#              MAC_PROJECT_DIR（默认 aishouhu/AIP，相对 Mac 用户主目录）
# MAC_HOST 为 DHCP 地址：2026-12-02 实测 192.168.0.100 开放 SSH，原 192.168.0.103 已被
# Windows 开发机占用；主机地址变化时用 MAC_HOST 覆盖，不要沿用旧值。
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MAC_USER="${MAC_USER:-mac}"
MAC_HOST="${MAC_HOST:-192.168.0.100}"
MAC_PROJECT_DIR="${MAC_PROJECT_DIR:-aishouhu/AIP}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new)

if [ -z "${MAC_PROJECT_DIR}" ] || [ "${MAC_PROJECT_DIR}" = "/" ]; then
  echo "拒绝执行：MAC_PROJECT_DIR 不能为空或 /" >&2
  exit 2
fi

for required in ios/AiShouHu.xcodeproj/project.pbxproj ios/Packages/AiShouHuCore/Package.swift; do
  if [ ! -f "${REPO_ROOT}/${required}" ]; then
    echo "缺少本地文件：${required}" >&2
    exit 2
  fi
done

echo "目标：${MAC_USER}@${MAC_HOST}:${MAC_PROJECT_DIR}"
echo "== 远端身份（只读） =="
ssh "${SSH_OPTS[@]}" "${MAC_USER}@${MAC_HOST}" \
  'echo "macOS: $(sw_vers -productVersion)"; echo "xcode-select: $(xcode-select -p)"; xcodebuild -version; echo "iphoneos SDK: $(xcrun --sdk iphoneos --show-sdk-version || echo unknown)"' \
  || { echo "SSH 认证失败：请确认密钥/凭据可用（BatchMode 下不接受交互口令）" >&2; exit 3; }

echo "== 传输 ios/ 与 scripts/ios/ =="
ssh "${SSH_OPTS[@]}" "${MAC_USER}@${MAC_HOST}" "mkdir -p '${MAC_PROJECT_DIR}'"
tar --exclude='ios/.tmp' -C "${REPO_ROOT}" -czf - ios scripts/ios \
  | ssh "${SSH_OPTS[@]}" "${MAC_USER}@${MAC_HOST}" "tar -C '${MAC_PROJECT_DIR}' -xzf -"

echo "== 校验关键文件摘要 =="
LOCAL_PBX="$(sha256sum "${REPO_ROOT}/ios/AiShouHu.xcodeproj/project.pbxproj" | cut -d' ' -f1)"
LOCAL_RESOLVED="$(sha256sum "${REPO_ROOT}/ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" | cut -d' ' -f1)"
REMOTE_SUMS="$(ssh "${SSH_OPTS[@]}" "${MAC_USER}@${MAC_HOST}" \
  "cd '${MAC_PROJECT_DIR}' && shasum -a 256 ios/AiShouHu.xcodeproj/project.pbxproj ios/AiShouHu.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved")"
echo "${REMOTE_SUMS}"
REMOTE_PBX="$(printf '%s\n' "${REMOTE_SUMS}" | awk '/project.pbxproj/{print $1}')"
REMOTE_RESOLVED="$(printf '%s\n' "${REMOTE_SUMS}" | awk '/Package.resolved/{print $1}')"

if [ "${LOCAL_PBX}" != "${REMOTE_PBX}" ] || [ "${LOCAL_RESOLVED}" != "${REMOTE_RESOLVED}" ]; then
  echo "同步校验失败：本地与远端摘要不一致" >&2
  exit 4
fi
echo "同步完成：project.pbxproj=${LOCAL_PBX} Package.resolved=${LOCAL_RESOLVED}"
