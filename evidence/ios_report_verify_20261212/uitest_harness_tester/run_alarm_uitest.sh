#!/bin/bash
# Alarm-silence App-level UI checks (simulator, current build).
# Verifies the window-level any-tap silencer does not swallow tab/navigation taps
# and does not change the guard state; the guard stop button still works.
set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
SRC=/private/tmp/aishouhu_mqtt_verify_20261202/ios
HARNESS=/private/tmp/aishouhu_mqtt_verify_20261202/evidence/ios_alarm_verify_20261204/uitest_harness_tester
DD=/tmp/aishouhu_retest3_dd
APP=$DD/Build/Products/Debug-iphonesimulator/AiShouHu.app
T1=TesterUITests/TesterShellUITests/testAnyTapDoesNotSwallowTabOrNavigation
T2=TesterUITests/TesterShellUITests/testAnyTapDoesNotChangeGuardState

echo "=== build simulator app ==="
cd "$SRC" || exit 2
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEV" -derivedDataPath "$DD" \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build \
  > /tmp/alarm_uitest_app_build.log 2>&1
echo "APP_BUILD_EXIT=$?"
tail -2 /tmp/alarm_uitest_app_build.log

echo "=== fresh install ==="
xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
xcrun simctl uninstall "$DEV" com.jinyuni.aishouhu || true
xcrun simctl install "$DEV" "$APP" || { echo INSTALL_FAILED; exit 3; }

echo "=== run alarm UI checks ==="
rm -rf /tmp/alarm_uitest_result.xcresult
cd "$HARNESS" || exit 4
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
  -derivedDataPath /tmp/mqtt_sim_uitest_dd CODE_SIGNING_ALLOWED=NO \
  -only-testing:"$T1" -only-testing:"$T2" \
  -resultBundlePath /tmp/alarm_uitest_result.xcresult \
  > /tmp/alarm_uitest.log 2>&1
RC=$?
echo "ALARM_UITEST_EXIT=$RC"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/alarm_uitest.log | tail -40
exit 0
