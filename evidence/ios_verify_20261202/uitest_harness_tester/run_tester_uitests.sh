#!/bin/bash
# Independent tester UI verification run on the authorized Mac simulator.
set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
SRC=/tmp/aishouhu_tester_20261202/ios
APP=/tmp/aishouhu_dd_sim/Build/Products/Debug-iphonesimulator/AiShouHu.app
HARNESS=/tmp/tester_uitest_harness

echo "=== simulator identity ==="
xcrun simctl list devices | /usr/bin/grep "$DEV" || true
uname -m; xcodebuild -version | head -2; sw_vers

echo "=== build app for simulator ==="
rm -rf /tmp/aishouhu_dd_sim
cd "$SRC" || exit 2
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination "platform=iOS Simulator,id=$DEV" -derivedDataPath /tmp/aishouhu_dd_sim \
  CODE_SIGNING_ALLOWED=NO build > /tmp/tester_sim_build.log 2>&1
echo "SIM_BUILD_EXIT=$?"
tail -3 /tmp/tester_sim_build.log

run_test() {
  NAME="$1"
  echo "=== run $NAME ==="
  xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
  echo "--- fresh install (clears app data) ---"
  xcrun simctl uninstall "$DEV" com.jinyuni.aishouhu || true
  xcrun simctl install "$DEV" "$APP" || { echo "INSTALL_FAILED"; return 1; }
  if [ "$NAME" = "testD_SeededDeviceShowsPlaceholderDashes" ]; then
    CONT="$(xcrun simctl get_app_container "$DEV" com.jinyuni.aishouhu data)"
    P="$CONT/Library/Preferences/com.jinyuni.aishouhu.plist"
    mkdir -p "$CONT/Library/Preferences"
    python3 "$HARNESS/seed_prefs_tester.py" "$P"
    plutil -p "$P"
    xcrun simctl spawn "$DEV" killall -9 cfprefsd 2>/dev/null || true
  fi
  rm -rf "/tmp/tester_result_$NAME.xcresult"
  cd "$HARNESS" || return 2
  xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests \
    -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
    -derivedDataPath /tmp/tester_uitest_dd CODE_SIGNING_ALLOWED=NO \
    -only-testing:"TesterUITests/TesterShellUITests/$NAME" \
    -resultBundlePath "/tmp/tester_result_$NAME.xcresult" \
    > "/tmp/tester_uitest_$NAME.log" 2>&1
  RC=$?
  echo "TEST_EXIT[$NAME]=$RC"
  tail -25 "/tmp/tester_uitest_$NAME.log"
  return $RC
}

FAILED=0
for T in testA_FirstLaunchConsentThenShell \
         testC_DeclineExitsWithoutRequestingPermissions \
         testB_DeniedNotificationDegradesAndDoesNotRepeat \
         testD_SeededDeviceShowsPlaceholderDashes \
         testE_LegalDocumentsOpen; do
  run_test "$T" || FAILED=$((FAILED+1))
done
echo "TOTAL_FAILED_TESTS=$FAILED"
