#!/usr/bin/env bash
# 在 Linux Swift 容器里运行 AiShouHuCore 的宿主测试。
#
# 用途：本机（Windows）没有 Swift/Xcode，且本轮 Mac SSH 认证不可用时，仍用真实
# Swift 5.10.1 编译器 + 系统 SQLite 执行同一份源码与测试。源码逐字节复制到临时目录，
# 不修改产品工程；临时目录里的 Package.swift 只补 Linux 缺失的 SQLite3 模块映射。
#
# 该结果**不替代** Mac 上的 `swift test` 与 `xcodebuild`（SwiftUI App target 只能在 macOS 编译）。
#
# 用法：
#   bash evidence/ios_local_data_20261202/run_core_tests_in_linux_container.sh
# 环境变量：
#   REPO     仓库根（默认 D:/mypro/beiwo2/AIP）
#   SCRATCH  临时目录（默认 D:/tmp/aishouhu_core_check）
#   IMAGE    Docker 镜像（默认 aishouhu-swift-test:5.10）
set -euo pipefail

REPO="${REPO:-D:/mypro/beiwo2/AIP}"
SCRATCH="${SCRATCH:-D:/tmp/aishouhu_core_check}"
IMAGE="${IMAGE:-aishouhu-swift-test:5.10}"
PACKAGE="$REPO/ios/Packages/AiShouHuCore"

echo "== 环境 =="
docker version --format 'docker server {{.Server.Version}}'

echo "== 复制源码（逐字节） =="
rm -rf "$SCRATCH"
mkdir -p "$SCRATCH/Sources" "$SCRATCH/Tests" "$SCRATCH/Sources/SQLite3"
cp -r "$PACKAGE/Sources/AiShouHuCore" "$SCRATCH/Sources/AiShouHuCore"
cp -r "$PACKAGE/Tests/AiShouHuCoreTests" "$SCRATCH/Tests/AiShouHuCoreTests"

cat > "$SCRATCH/Package.swift" <<'SWIFT'
// swift-tools-version:5.7
// 仅用于 Linux 容器验证：Apple SDK 自带 SQLite3 模块，Linux 用同名 systemLibrary 补齐。
import PackageDescription

let package = Package(
    name: "AiShouHuCore",
    products: [.library(name: "AiShouHuCore", targets: ["AiShouHuCore"])],
    dependencies: [],
    targets: [
        .systemLibrary(
            name: "SQLite3",
            path: "Sources/SQLite3",
            pkgConfig: "sqlite3",
            providers: [.apt(["libsqlite3-dev"])]
        ),
        .target(name: "AiShouHuCore", dependencies: ["SQLite3"], path: "Sources/AiShouHuCore"),
        .testTarget(
            name: "AiShouHuCoreTests",
            dependencies: ["AiShouHuCore"],
            path: "Tests/AiShouHuCoreTests"
        )
    ]
)
SWIFT

cat > "$SCRATCH/Sources/SQLite3/module.modulemap" <<'MAP'
module SQLite3 [system] {
    header "shim.h"
    link "sqlite3"
    export *
}
MAP

cat > "$SCRATCH/Sources/SQLite3/shim.h" <<'H'
#include <sqlite3.h>
H

echo "== 源码一致性（仓库 vs 临时目录） =="
( cd "$PACKAGE" && find Sources Tests -name '*.swift' -print0 | sort -z | xargs -0 sha256sum ) > "$SCRATCH/repo.sha256"
( cd "$SCRATCH" && find Sources/AiShouHuCore Tests -name '*.swift' -print0 | sort -z | xargs -0 sha256sum | sed 's#Sources/AiShouHuCore#Sources/AiShouHuCore#' ) > "$SCRATCH/scratch.sha256"
if diff -q "$SCRATCH/repo.sha256" "$SCRATCH/scratch.sha256" >/dev/null; then
  echo "OK  $(wc -l < "$SCRATCH/repo.sha256") 个 Swift 文件逐字节一致"
else
  echo "FAIL 源码不一致" >&2
  diff "$SCRATCH/repo.sha256" "$SCRATCH/scratch.sha256" >&2 || true
  exit 1
fi

echo "== 准备镜像（含 libsqlite3-dev/pkg-config） =="
if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  printf 'FROM swift:5.10-jammy\nRUN apt-get update -qq && apt-get install -y -qq libsqlite3-dev pkg-config >/dev/null\n' \
    | docker build -q -t "$IMAGE" -
fi

echo "== swift test =="
MSYS_NO_PATHCONV=1 docker run --rm \
  -v "${SCRATCH}:/work" -w /work "$IMAGE" \
  bash -lc 'swift --version && swift test 2>&1'
