#!/bin/bash
# Independent simulator check for the BLE discovery unavailable-state branch.
set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
SRC=/tmp/aishouhu_ble_reverify_20261202/ios
HARNESS=/tmp/aishouhu_ble_reverify_20261202/evidence/ios_ble_reverify_20261202/uitest_harness_tester
DD=/tmp/aishouhu_localdata_dd
APP=$DD/Build/Products/Debug-iphonesimulator/AiShouHu.app
NAME=testGatewayScanUnavailableStateIsVisible

echo "=== simulator ==="
xcrun simctl list devices | /usr/bin/grep "$DEV" || true

echo "=== build simulator app (reuse resolved SPM checkouts) ==="
if [ ! -d "$DD/SourcePackages" ]; then echo "missing SourcePackages"; exit 2; fi
cd "$SRC" || exit 2
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEV" -derivedDataPath "$DD" \
  -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build \
  > /tmp/ble_sim_build.log 2>&1
echo "SIM_BUILD_EXIT=$?"
tail -3 /tmp/ble_sim_build.log

echo "=== fresh install ==="
xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
xcrun simctl uninstall "$DEV" com.jinyuni.aishouhu || true
xcrun simctl install "$DEV" "$APP" || { echo INSTALL_FAILED; exit 3; }

echo "=== run $NAME ==="
rm -rf "/tmp/ble_uitest_result_$NAME.xcresult"
cd "$HARNESS" || exit 4
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
  -derivedDataPath /tmp/lv_uitest_dd CODE_SIGNING_ALLOWED=NO \
  -only-testing:"TesterUITests/TesterShellUITests/$NAME" \
  -resultBundlePath "/tmp/ble_uitest_result_$NAME.xcresult" \
  > "/tmp/ble_uitest_$NAME.log" 2>&1
RC=$?
echo "UITEST_EXIT=$RC"
tail -30 "/tmp/ble_uitest_$NAME.log"
exit $RC
