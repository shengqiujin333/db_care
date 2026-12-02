#!/bin/bash
# Fix verification A: cold launch with the saved gateway/bound ID from B.
set -u
: "${MAC_UNLOCK_PW:?MAC_UNLOCK_PW not set}"
TEAM=M72X5MLWSN
DEST=00008110-001179523E53801E
KEYCHAIN=/Users/mac/Library/Keychains/login.keychain-db
ROOT=/tmp/aishouhu_fixverify_20261202
HARNESS=$ROOT/evidence/ios_ble_fixverify_20261202/uitest_harness_tester
TEST=TesterUITests/TesterShellUITests/testColdLaunchSavedGatewayAfterFix

security unlock-keychain -p "$MAC_UNLOCK_PW" "$KEYCHAIN" >/dev/null 2>&1
echo "KEYCHAIN_UNLOCK_EXIT=$?"

cd "$HARNESS" || exit 2
rm -rf /tmp/fix_cold_result.xcresult
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests -configuration Debug \
  -destination "platform=iOS,id=$DEST" -derivedDataPath /tmp/fix_cold_uitest_dd \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY='Apple Development' \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  -only-testing:"$TEST" -resultBundlePath /tmp/fix_cold_result.xcresult \
  > /tmp/fix_cold_uitest.log 2>&1
echo "FIX_COLD_EXIT=$?"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/fix_cold_uitest.log | tail -70
exit 0
