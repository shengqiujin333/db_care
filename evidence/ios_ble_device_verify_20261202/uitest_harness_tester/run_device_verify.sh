#!/bin/bash
# Independent real-device verification for the BLE gateway link.
# Unlock password comes only from MAC_UNLOCK_PW (never written to logs/evidence).
set -u
: "${MAC_UNLOCK_PW:?MAC_UNLOCK_PW not set}"

TEAM=M72X5MLWSN
DEVICE=9933C55E-D770-55AD-8866-A02EFA325B3F
DEST=00008110-001179523E53801E
KEYCHAIN=/Users/mac/Library/Keychains/login.keychain-db
ROOT=/tmp/aishouhu_device_verify_20261202
SRC=$ROOT/ios
HARNESS=$ROOT/evidence/ios_ble_device_verify_20261202/uitest_harness_tester
DD=/tmp/aishouhu_localdata_dd
APP=$DD/Build/Products/Debug-iphoneos/AiShouHu.app
TEST=TesterUITests/TesterShellUITests/testRealGatewayScanSaveReadBindCadenceAndClear

echo "=== unlock keychain ==="
security unlock-keychain -p "$MAC_UNLOCK_PW" "$KEYCHAIN" >/dev/null 2>&1
echo "KEYCHAIN_UNLOCK_EXIT=$?"

echo "=== signed product build ==="
cd "$SRC" || exit 2
xcodebuild \
  -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath "$DD" \
  -disableAutomaticPackageResolution \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  build > /tmp/device_verify_signed_build.log 2>&1
echo "SIGNED_BUILD_EXIT=$?"
tail -4 /tmp/device_verify_signed_build.log

echo "=== codesign verify ==="
codesign --verify --deep --strict "$APP" > /tmp/device_verify_codesign.log 2>&1
echo "CODESIGN_EXIT=$?"
codesign -dv --entitlements :- "$APP" >> /tmp/device_verify_codesign.log 2>&1
tail -12 /tmp/device_verify_codesign.log

echo "=== fresh install ==="
xcrun devicectl device uninstall app --device $DEVICE com.jinyuni.aishouhu > /tmp/device_verify_uninstall.log 2>&1
echo "UNINSTALL_EXIT=$?"
xcrun devicectl device install app --device $DEVICE "$APP" > /tmp/device_verify_install.log 2>&1
echo "INSTALL_EXIT=$?"
tail -4 /tmp/device_verify_install.log

echo "=== real-device UI flow ==="
cd "$HARNESS" || exit 3
rm -rf /tmp/device_verify_result.xcresult
xcodebuild test \
  -project TesterUITests.xcodeproj -scheme TesterUITests -configuration Debug \
  -destination "platform=iOS,id=$DEST" -derivedDataPath /tmp/device_verify_uitest_dd \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY='Apple Development' \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  -only-testing:"$TEST" \
  -resultBundlePath /tmp/device_verify_result.xcresult \
  > /tmp/device_verify_uitest.log 2>&1
echo "DEVICE_UITEST_EXIT=$?"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/device_verify_uitest.log | tail -60
exit 0
