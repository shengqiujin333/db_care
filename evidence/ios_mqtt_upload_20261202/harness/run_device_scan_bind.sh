#!/bin/bash
# Scan toggle validation + (if discoverable) save/read/bind/0xA1 + cold-launch state.
set -u
: "${MAC_UNLOCK_PW:?MAC_UNLOCK_PW not set}"
TEAM=M72X5MLWSN
DEST=00008110-001179523E53801E
KEYCHAIN=/Users/mac/Library/Keychains/login.keychain-db
ROOT=/tmp/aishouhu_device_verify_20261202
HARNESS=$ROOT/evidence/ios_ble_device_verify_20261202/uitest_harness_tester
TEST=TesterUITests/TesterShellUITests/testRealGatewayScanToggleBindWriteAndColdLaunch

security unlock-keychain -p "$MAC_UNLOCK_PW" "$KEYCHAIN" >/dev/null 2>&1
echo "KEYCHAIN_UNLOCK_EXIT=$?"

cd "$HARNESS" || exit 2
rm -rf /tmp/device_scanbind_result.xcresult
xcodebuild test \
  -project TesterUITests.xcodeproj -scheme TesterUITests -configuration Debug \
  -destination "platform=iOS,id=$DEST" -derivedDataPath /tmp/device_scanbind_uitest_dd \
  DEVELOPMENT_TEAM=$TEAM CODE_SIGN_STYLE=Automatic -allowProvisioningUpdates \
  CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_IDENTITY='Apple Development' \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  -only-testing:"$TEST" \
  -resultBundlePath /tmp/device_scanbind_result.xcresult \
  > /tmp/device_scanbind_uitest.log 2>&1
echo "SCANBIND_EXIT=$?"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' /tmp/device_scanbind_uitest.log | tail -80
exit 0
