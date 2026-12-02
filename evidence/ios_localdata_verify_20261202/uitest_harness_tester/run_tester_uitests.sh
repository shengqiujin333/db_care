#!/bin/bash
# Independent simulator verification for ios/local-data app wiring.
set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
SRC=/tmp/aishouhu_localdata_verify_20261202/ios
ROOT=/tmp/aishouhu_localdata_verify_20261202
HARNESS="$ROOT/evidence/ios_localdata_verify_20261202/uitest_harness_tester"
APP=/tmp/aishouhu_localdata_dd/Build/Products/Debug-iphonesimulator/AiShouHu.app
NAME=testLocalDataDefaultsAddGuardPersistenceAndDelete

echo "=== simulator ==="
xcrun simctl list devices | /usr/bin/grep "$DEV" || true

echo "=== build simulator app (reuse resolved SPM checkouts, no network fetch) ==="
DD=/tmp/aishouhu_localdata_dd
if [ ! -d "$DD/SourcePackages" ]; then
  echo "missing resolved SourcePackages under $DD"
  exit 2
fi
cd "$SRC" || exit 2
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEV" -derivedDataPath "$DD" \
  -disableAutomaticPackageResolution \
  CODE_SIGNING_ALLOWED=NO build > /tmp/lv_sim_build.log 2>&1
echo "SIM_BUILD_EXIT=$?"
tail -3 /tmp/lv_sim_build.log

echo "=== fresh install ==="
xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
xcrun simctl uninstall "$DEV" com.jinyuni.aishouhu || true
xcrun simctl install "$DEV" "$APP" || { echo INSTALL_FAILED; exit 3; }

echo "=== run $NAME ==="
rm -rf "/tmp/lv_uitest_result_$NAME.xcresult"
cd "$HARNESS" || exit 4
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
  -derivedDataPath /tmp/lv_uitest_dd CODE_SIGNING_ALLOWED=NO \
  -only-testing:"TesterUITests/TesterShellUITests/$NAME" \
  -resultBundlePath "/tmp/lv_uitest_result_$NAME.xcresult" \
  > "/tmp/lv_uitest_$NAME.log" 2>&1
RC=$?
echo "UITEST_EXIT=$RC"
tail -40 "/tmp/lv_uitest_$NAME.log"
exit $RC
