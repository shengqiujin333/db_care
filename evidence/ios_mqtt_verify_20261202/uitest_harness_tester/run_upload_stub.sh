#!/bin/bash
# App-level upload integration against a local HTTP stub (fake server, no production writes).
# usage: [SEED_MODE=running|stopped|no-phone|short-guard] [TAG=name] run_upload_stub.sh <200|401> <testMethod>
set -u
MODE=${1:-200}
TEST=${2:-testUploadStubAccepted200}
SEED_MODE=${SEED_MODE:-running}
TAG=${TAG:-$MODE}
DEV=99E3934E-56AC-4B55-B468-EAD0E9ED2DA7
ROOT=/tmp/aishouhu_mqtt_verify_20261202
HARNESS=$ROOT/evidence/ios_mqtt_verify_20261202/uitest_harness_tester
APP=/tmp/aishouhu_retest3_dd/Build/Products/Debug-iphonesimulator/AiShouHu.app
BUNDLE=com.jinyuni.aishouhu

echo "=== fresh install ==="
xcrun simctl bootstatus "$DEV" -b || xcrun simctl boot "$DEV" || true
xcrun simctl uninstall "$DEV" "$BUNDLE" || true
xcrun simctl install "$DEV" "$APP" || { echo INSTALL_FAILED; exit 3; }

echo "=== seed app state directly (mode=$SEED_MODE, no pre-launch) ==="
CONT="$(xcrun simctl get_app_container "$DEV" "$BUNDLE" data)"
echo "container=$CONT"
python3 "$HARNESS/seed_upload_state.py" "$CONT" "$SEED_MODE"
xcrun simctl spawn "$DEV" killall -9 cfprefsd 2>/dev/null || true

echo "=== start local stub mode=$MODE ==="
rm -f /tmp/upload_stub_requests.log
python3 "$HARNESS/upload_stub.py" --mode "$MODE" --port 18080 > /tmp/upload_stub_server.log 2>&1 &
STUB_PID=$!
STUB_READY=0
for ((i=0; i<25; i++)); do
  if python3 -c "import socket; s=socket.socket(); s.settimeout(0.2); s.connect(('127.0.0.1', 18080)); s.close()" 2>/dev/null; then
    STUB_READY=1
    break
  fi
  sleep 0.2
done
if [ "$STUB_READY" != "1" ]; then
  echo "STUB_NOT_READY"
  cat /tmp/upload_stub_server.log
  kill "$STUB_PID" 2>/dev/null || true
  exit 5
fi
echo "stub_pid=$STUB_PID ready=$STUB_READY"

echo "=== run $TEST (tag=$TAG) ==="
rm -rf "/tmp/upload_stub_result_$TAG.xcresult"
cd "$HARNESS" || exit 4
xcodebuild test -project TesterUITests.xcodeproj -scheme TesterUITests \
  -configuration Debug -destination "platform=iOS Simulator,id=$DEV" \
  -derivedDataPath /tmp/mqtt_sim_uitest_dd CODE_SIGNING_ALLOWED=NO \
  -only-testing:"TesterUITests/TesterShellUITests/$TEST" \
  -resultBundlePath "/tmp/upload_stub_result_$TAG.xcresult" \
  > "/tmp/upload_stub_uitest_$TAG.log" 2>&1
RC=$?
echo "UPLOAD_UITEST_EXIT=$RC"
/usr/bin/grep -E 'DEVSUMMARY|Test Case|TEST SUCCEEDED|TEST FAILED|error:' "/tmp/upload_stub_uitest_$TAG.log" | tail -30

kill "$STUB_PID" 2>/dev/null || true
sleep 0.5
echo "=== stub requests ==="
if [ -f /tmp/upload_stub_requests.log ]; then cat /tmp/upload_stub_requests.log; else echo NO_STUB_REQUESTS; fi
echo "=== outbox after test ==="
DB="$CONT/Library/Application Support/AiShouHu/bwtemperature_database1.sqlite"
sqlite3 "$DB" "SELECT COUNT(*) AS pending FROM pending_uploads; SELECT device_id,time,attempts,next_attempt_at FROM pending_uploads;" 2>&1 || true
exit 0
