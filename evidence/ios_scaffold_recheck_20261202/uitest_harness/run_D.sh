set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
APP=/tmp/aishouhu_dd_sim/Build/Products/Debug-iphonesimulator/AiShouHu.app
TESTNAME=testSeededDeviceCardShowsPlaceholderDashes
echo "device=$DEV app=$APP test=$TESTNAME"
xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
echo "=== fresh install ==="
xcrun simctl uninstall "$DEV" com.jinyuni.aishouhu || true
xcrun simctl install "$DEV" "$APP"
CONT="$(xcrun simctl get_app_container "$DEV" com.jinyuni.aishouhu data)"
P="$CONT/Library/Preferences/com.jinyuni.aishouhu.plist"
echo "container=$CONT"
mkdir -p "$CONT/Library/Preferences"
python3 /tmp/seed_prefs.py "$P"
echo "=== seeded prefs (test fixture) ==="
plutil -p "$P"
xcrun simctl spawn "$DEV" killall -9 cfprefsd 2>/dev/null || true
rm -rf "/tmp/uitest_result_$TESTNAME.xcresult"
echo "=== run $TESTNAME ==="
cd /tmp/uitestharness
xcodebuild test -project UITestHarness.xcodeproj -scheme UITestHarness \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
  -derivedDataPath /tmp/uitest_dd CODE_SIGNING_ALLOWED=NO \
  -only-testing:"UITestHarness/ShellUITests/$TESTNAME" \
  -resultBundlePath "/tmp/uitest_result_$TESTNAME.xcresult" 2>&1 | tail -45
