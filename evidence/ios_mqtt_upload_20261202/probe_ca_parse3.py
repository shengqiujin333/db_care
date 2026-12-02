#!/usr/bin/env python3
"""打印随包 CA 文件前若干字符的 Unicode 标量与行拆分结果。"""
import os
import warnings

warnings.filterwarnings("ignore")
import paramiko

SWIFT = r'''
import Foundation
let path = "/tmp/aishouhu_device_dd/Build/Products/Debug-iphoneos/AiShouHu.app/jd-ca.crt"
let data = try! Data(contentsOf: URL(fileURLWithPath: path))
let pem = String(data: data, encoding: .utf8)!
print("count=\(pem.count) scalars=\(pem.unicodeScalars.count)")
let head = pem.prefix(30)
print("headScalars=" + head.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: ","))
let lines = pem.split(separator: "\n", omittingEmptySubsequences: false)
print("lines=\(lines.count)")
if let first = lines.first {
    print("firstCount=\(first.count)")
    print("firstScalars=" + first.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: ","))
    print("firstEqualsHeader=\(first == "-----BEGIN CERTIFICATE-----")")
    print("firstTrimEqualsHeader=\(first.trimmingCharacters(in: .whitespacesAndNewlines) == "-----BEGIN CERTIFICATE-----")")
}
print("containsCR=\(pem.unicodeScalars.contains { $0.value == 13 })")
print("containsLF=\(pem.unicodeScalars.contains { $0.value == 10 })")
'''


def main() -> int:
    password = os.environ.get("MAC_SSH_PASSWORD")
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(
        "192.168.0.100", username="mac", password=password, timeout=25,
        allow_agent=False, look_for_keys=False,
    )
    sftp = client.open_sftp()
    with sftp.open("/tmp/ca_parse_check3.swift", "w") as handle:
        handle.write(SWIFT)
    sftp.close()
    stdin, stdout, stderr = client.exec_command("swift /tmp/ca_parse_check3.swift 2>&1", timeout=300)
    print(stdout.read().decode("utf-8", "replace"))
    print(stderr.read().decode("utf-8", "replace")[:300])
    # 顺带对比 bundle 与仓库文件摘要
    stdin, stdout, stderr = client.exec_command(
        "shasum -a 256 '/tmp/aishouhu_device_dd/Build/Products/Debug-iphoneos/AiShouHu.app/jd-ca.crt' "
        "'/tmp/aishouhu_device_20261202/AIP/ios/AiShouHu/Resources/jd-ca.crt' 2>&1",
        timeout=120,
    )
    print(stdout.read().decode("utf-8", "replace"))
    client.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
