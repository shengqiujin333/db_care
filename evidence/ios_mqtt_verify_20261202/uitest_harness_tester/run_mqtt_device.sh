#!/bin/bash
# Real-device MQTT TLS/CONNACK attempt with a placeholder platform code.
set -u
: "${MAC_UNLOCK_PW:?MAC_UNLOCK_PW not set}"
TEAM=M72X5MLWSN
DEVICE=9933C55E-D770-55AD-8866-A02EFA325B3F
DEST=00008110-001179523E53801E
KEYCHAIN=/Users/mac/Library/Keychains/login.keychain-db
ROOT=/tmp/aishouhu_mqtt_verify_20261202
SRC=$ROOT/ios
HARNESS=$ROOT/evidence/ios_mqtt_verify_20261202/uitest_harness_tester
DD=/tmp/aishouhu_localdata_dd
APP=$DD/Build/Products/Debug-iphoneos/AiShouHu.app
TEST=TesterUITests/TesterShellUITests/testMqttTlsAndConnAckPlaceholder

security unlock-keychain -p "$MAC_UNLOCK_PW" "$KEYCHAIN" >/dev/null 2>&1
echo "KEYCHAIN_UNLOCK_EXIT=$?"

echo "=== signed build ==="
cd "$SRC" || exit 2
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath "$DD" \
  -disableAutomaticPackageResolution \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  build > /tmp/mqtt_device_build.log 2>&1
echo "SIGNED_BUILD_EXIT=$?"
tail -3 /tmp/mqtt_device_build.log
codesign --verify --deep --strict "$APP" > /tmp/mqtt_device_codesign.log 2>&1
echo "CODESIGN_EXIT=$?"

echo "=== fresh install ==="
xcrun devicectl device uninstall app --device $DEVICE com.jinyuni.aishouhu > /tmp/mqtt_device_uninstall.log 2>&1
echo "UNINSTALL_EXIT=$?"
xcrun devicectl device install app --device $DEVICE "$APP" > /tmp/mqtt_device_install.log 2>&1
echo "INSTALL_EXIT=$?"

echo "=== run $TEST on device ==="
rm -rf /tmp/mqtt_device_result.xcresult
cd "$HARNESS" || exit 3
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests -configuration Debug \
  -destination "platform=iOS,id=$DEST" -derivedDataPath /tmp/mqtt_device_uitest_dd \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY='Apple Development' \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  -only-testing:"$TEST" -resultBundlePath /tmp/mqtt_device_result.xcresult \
  > /tmp/mqtt_device_uitest.log 2>&1
echo "DEVICE_UITEST_EXIT=$?"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/mqtt_device_uitest.log | tail -50
exit 0
