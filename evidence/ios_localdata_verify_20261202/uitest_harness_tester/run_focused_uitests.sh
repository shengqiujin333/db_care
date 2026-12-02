#!/bin/bash
# Focused diagnostics; uses the app container and installed build from the prior run
# (persisted device + running guard), so it intentionally does NOT uninstall.
set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
HARNESS=/tmp/aishouhu_localdata_verify_20261202/evidence/ios_localdata_verify_20261202/uitest_harness_tester

for NAME in testHomeGuardReflectsToggleWithoutRelaunch testDeletedDeviceCardRemovesImmediately; do
  echo "=== run $NAME ==="
  rm -rf "/tmp/lv_focus_$NAME.xcresult"
  cd "$HARNESS" || exit 2
  xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests \
    -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
    -derivedDataPath /tmp/lv_uitest_dd CODE_SIGNING_ALLOWED=NO \
    -only-testing:"TesterUITests/TesterShellUITests/$NAME" \
    -resultBundlePath "/tmp/lv_focus_$NAME.xcresult" \
    > "/tmp/lv_focus_$NAME.log" 2>&1
  echo "EXIT[$NAME]=$?"
  tail -20 "/tmp/lv_focus_$NAME.log"
done
