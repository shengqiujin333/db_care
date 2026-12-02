set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
APP=/tmp/aishouhu_dd_sim/Build/Products/Debug-iphonesimulator/AiShouHu.app
TESTNAME=testDeclineExitsWithoutRequestingPermissions
echo "device=$DEV app=$APP test=$TESTNAME"
xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
echo "=== fresh install (clears app data) ==="
xcrun simctl uninstall "$DEV" com.jinyuni.aishouhu || true
xcrun simctl install "$DEV" "$APP"
rm -rf "/tmp/uitest_result_$TESTNAME.xcresult"
echo "=== run $TESTNAME ==="
cd /tmp/uitestharness
xcodebuild test -project UITestHarness.xcodeproj -scheme UITestHarness \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
  -derivedDataPath /tmp/uitest_dd CODE_SIGNING_ALLOWED=NO \
  -only-testing:"UITestHarness/ShellUITests/$TESTNAME" \
  -resultBundlePath "/tmp/uitest_result_$TESTNAME.xcresult" 2>&1 | tail -50
echo "=== container prefs after test (decline must not persist consent) ==="
CONT="$(xcrun simctl get_app_container "$DEV" com.jinyuni.aishouhu data || true)"
echo "container=$CONT"
if [ -n "$CONT" ]; then
  /usr/libexec/PlistBuddy -c Print "$CONT/Library/Preferences/com.jinyuni.aishouhu.plist" || echo "NO_USERDEFAULTS_PLIST"
fi
echo "=== app process state ==="
xcrun simctl spawn "$DEV" launchctl list 2>/dev/null | /usr/bin/grep -i aishouhu || echo "NO_AISHOUHU_PROCESS"
