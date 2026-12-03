#!/bin/bash
# Simulator MQTT TLS/CONNACK test (Mac network).
set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
SRC=/tmp/aishouhu_mqtt_verify_20261202/ios
HARNESS=/tmp/aishouhu_mqtt_verify_20261202/evidence/ios_mqtt_verify_20261202/uitest_harness_tester
DD=/tmp/aishouhu_localdata_dd
APP=$DD/Build/Products/Debug-iphonesimulator/AiShouHu.app
TEST=TesterUITests/TesterShellUITests/testMqttTlsAndConnAckPlaceholder

echo "=== build simulator app ==="
cd "$SRC" || exit 2
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEV" -derivedDataPath "$DD" \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build \
  > /tmp/mqtt_sim_build.log 2>&1
echo "SIM_BUILD_EXIT=$?"
tail -3 /tmp/mqtt_sim_build.log

echo "=== fresh install ==="
xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
xcrun simctl uninstall "$DEV" com.jinyuni.aishouhu || true
xcrun simctl install "$DEV" "$APP" || { echo INSTALL_FAILED; exit 3; }

echo "=== run $TEST ==="
rm -rf /tmp/mqtt_sim_result.xcresult
cd "$HARNESS" || exit 4
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
  -derivedDataPath /tmp/mqtt_sim_uitest_dd CODE_SIGNING_ALLOWED=NO \
  -only-testing:"$TEST" -resultBundlePath /tmp/mqtt_sim_result.xcresult \
  > /tmp/mqtt_sim_uitest.log 2>&1
echo "SIM_UITEST_EXIT=$?"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/mqtt_sim_uitest.log | tail -50
exit 0
