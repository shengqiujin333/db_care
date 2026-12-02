#!/bin/bash
# Fix verification B: signed build, clean install, first filtered scan after cold start,
# save/read, bind real ID, manual read -> 0xA1, toggle check.
set -u
: "${MAC_UNLOCK_PW:?MAC_UNLOCK_PW not set}"
TEAM=M72X5MLWSN
DEVICE=9933C55E-D770-55AD-8866-A02EFA325B3F
DEST=00008110-001179523E53801E
KEYCHAIN=/Users/mac/Library/Keychains/login.keychain-db
ROOT=/tmp/aishouhu_fixverify_20261202
SRC=$ROOT/ios
HARNESS=$ROOT/evidence/ios_ble_fixverify_20261202/uitest_harness_tester
DD=/tmp/aishouhu_localdata_dd
APP=$DD/Build/Products/Debug-iphoneos/AiShouHu.app
TEST=TesterUITests/TesterShellUITests/testColdStartFirstScanAndBind

security unlock-keychain -p "$MAC_UNLOCK_PW" "$KEYCHAIN" >/dev/null 2>&1
echo "KEYCHAIN_UNLOCK_EXIT=$?"

echo "=== signed build (current fix source) ==="
cd "$SRC" || exit 2
xcodebuild -project AiShouHu.xcodeproj -scheme AiShouHu -configuration Debug \
  -destination 'generic/platform=iOS' -derivedDataPath "$DD" \
  -disableAutomaticPackageResolution \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  build > /tmp/fix_signed_build.log 2>&1
echo "SIGNED_BUILD_EXIT=$?"
tail -4 /tmp/fix_signed_build.log
codesign --verify --deep --strict "$APP" > /tmp/fix_codesign.log 2>&1
echo "CODESIGN_EXIT=$?"

echo "=== clean install ==="
xcrun devicectl device uninstall app --device $DEVICE com.jinyuni.aishouhu > /tmp/fix_uninstall.log 2>&1
echo "UNINSTALL_EXIT=$?"
xcrun devicectl device install app --device $DEVICE "$APP" > /tmp/fix_install.log 2>&1
echo "INSTALL_EXIT=$?"

echo "=== test B ==="
cd "$HARNESS" || exit 3
rm -rf /tmp/fix_scan_result.xcresult
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests -configuration Debug \
  -destination "platform=iOS,id=$DEST" -derivedDataPath /tmp/fix_scan_uitest_dd \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY='Apple Development' \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  -only-testing:"$TEST" -resultBundlePath /tmp/fix_scan_result.xcresult \
  > /tmp/fix_scan_uitest.log 2>&1
echo "FIX_SCAN_EXIT=$?"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/fix_scan_uitest.log | tail -70
exit 0
