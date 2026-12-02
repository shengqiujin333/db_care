set -u
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
APP=/tmp/aishouhu_dd_sim/Build/Products/Debug-iphonesimulator/AiShouHu.app
TESTNAME=testLegalDocumentsOpenFromConsent
echo "device=$DEV app=$APP test=$TESTNAME"
xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
echo "=== fresh install ==="
xcrun simctl uninstall "$DEV" com.jinyuni.aishouhu || true
xcrun simctl install "$DEV" "$APP"
rm -rf "/tmp/uitest_result_$TESTNAME.xcresult"
echo "=== run $TESTNAME ==="
cd /tmp/uitestharness
xcodebuild test -project UITestHarness.xcodeproj -scheme UITestHarness \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
  -derivedDataPath /tmp/uitest_dd CODE_SIGNING_ALLOWED=NO \
  -only-testing:"UITestHarness/ShellUITests/$TESTNAME" \
  -resultBundlePath "/tmp/uitest_result_$TESTNAME.xcresult" 2>&1 | tail -45
