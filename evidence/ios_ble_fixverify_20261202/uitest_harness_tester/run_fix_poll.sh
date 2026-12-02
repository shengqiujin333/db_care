#!/bin/bash
# Poll the real Bluetooth-off scan status transition and recovery.
set -u
: "${MAC_UNLOCK_PW:?MAC_UNLOCK_PW not set}"
TEAM=M72X5MLWSN
DEST=00008110-001179523E53801E
KEYCHAIN=/Users/mac/Library/Keychains/login.keychain-db
ROOT=/tmp/aishouhu_fixverify_20261202
HARNESS=$ROOT/evidence/ios_ble_fixverify_20261202/uitest_harness_tester
TEST=TesterUITests/TesterShellUITests/testBluetoothOffScanStatePolling
security unlock-keychain -p "$MAC_UNLOCK_PW" "$KEYCHAIN" >/dev/null 2>&1
cd "$HARNESS" || exit 2
rm -rf /tmp/fix_poll_result.xcresult
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests -configuration Debug \
  -destination "platform=iOS,id=$DEST" -derivedDataPath /tmp/fix_poll_uitest_dd \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY='Apple Development' \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  -only-testing:"$TEST" -resultBundlePath /tmp/fix_poll_result.xcresult \
  > /tmp/fix_poll_uitest.log 2>&1
echo "FIX_POLL_EXIT=$?"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/fix_poll_uitest.log | tail -40
exit 0
