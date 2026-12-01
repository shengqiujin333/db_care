#!/usr/bin/env bash
# APP-CI A-TEST: time/range boundaries + service/process reset checks.
set -u
ADB="D:/software/platform-tools-latest-windows/platform-tools/adb.exe"
SERIAL="12f046690506"
EV="D:/mypro/beiwo2/AIP/evidence/android_controlled_reading_input_verify_20261202"
DEV="com.jinyuni.dengbei_care"
RCV="$DEV/.atest.TestFeedReceiver"
A_EN="$DEV.atest.ENABLE"
A_FEED="$DEV.atest.FEED"
SUMMARY="$EV/22_reset_and_boundaries_summary.txt"
: > "$SUMMARY"

now() { $ADB -s "$SERIAL" shell date +%s | tr -d '\r'; }

step() { # step <id> <description> <args...>
  local id="$1"; shift
  local desc="$1"; shift
  $ADB -s "$SERIAL" logcat -c
  $ADB -s "$SERIAL" shell am broadcast -n "$RCV" "$@" > "$EV/22_${id}_broadcast.txt" 2>&1
  sleep 1.5
  $ADB -s "$SERIAL" logcat -d -v threadtime > "$EV/22_${id}_logcat.txt" 2>&1
  local feed
  feed=$(sed -n '/AtestFeed/p' "$EV/22_${id}_logcat.txt" | tr -d '\r')
  {
    echo "== $id: $desc"
    echo "   command: am broadcast -n $RCV $*"
    echo "   $(sed -n '1p' "$EV/22_${id}_broadcast.txt" | tr -d '\r')"
    echo "$feed" | sed 's/^/   /'
    echo
  } >> "$SUMMARY"
  echo "-- $id --"; echo "$feed"
}

# fresh enable clears the non-decreasing time record
step E0_enable "ATEST_ENABLE (reset time record)" -a "$A_EN"
NOW=$(now)
step E1_window_edge "time_sec=now-3595 (inside window)" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec $((NOW-3595)) --es seq edge1
step E2_recent "time_sec=now-60" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec $((NOW-60)) --es seq edge2
step E3_future60 "time_sec=now+60" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec $((NOW+60)) --es seq fut60
step E4_t_low_boundary "t_x10=-400 h_x10=0 (range boundaries)" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 -400 --ei h_x10 0 --el time_sec "$NOW" --es seq bndlo
step E5_t_high_boundary "t_x10=1000 h_x10=1000 (range boundaries)" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 1000 --ei h_x10 1000 --el time_sec "$NOW" --es seq bndhi

# service lifecycle: stop running foreground service -> service_not_running
step S0_enable "ATEST_ENABLE (service running)" -a "$A_EN"
$ADB -s "$SERIAL" shell am stopservice -n "$DEV/.MqtttService" > "$EV/22_S1_stopservice.txt" 2>&1
sleep 2
$ADB -s "$SERIAL" shell dumpsys activity services "$DEV" > "$EV/22_S1_services_after_stop.txt" 2>&1
NOW=$(now)
step S1_feed_after_service_stop "FEED after service stopped" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq svcstop
# restart service (same process/Activity stays), expect service_recreated reset
$ADB -s "$SERIAL" shell am startservice -n "$DEV/.MqtttService" > "$EV/22_S2_startservice.txt" 2>&1
sleep 3
$ADB -s "$SERIAL" shell dumpsys activity services "$DEV" > "$EV/22_S2_services_after_start.txt" 2>&1
NOW=$(now)
step S2_feed_after_service_restart "FEED after service restarted" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq svcnew

# process death resets the in-memory enable flag
step P0_enable "ATEST_ENABLE before force-stop" -a "$A_EN"
$ADB -s "$SERIAL" shell am force-stop "$DEV" > "$EV/22_P1_forcestop.txt" 2>&1
sleep 2
$ADB -s "$SERIAL" shell pidof "$DEV" > "$EV/22_P1_pid_after_forcestop.txt" 2>&1
$ADB -s "$SERIAL" shell monkey -p "$DEV" -c android.intent.category.LAUNCHER 1 > "$EV/22_P1_relaunch.txt" 2>&1
sleep 5
$ADB -s "$SERIAL" shell pidof "$DEV" > "$EV/22_P1_pid_after_relaunch.txt" 2>&1
NOW=$(now)
step P1_feed_after_process_death "FEED after process death+relaunch, without ENABLE" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq pdth
step P2_enable_after_death "ATEST_ENABLE after process death" -a "$A_EN"
NOW=$(now)
step P3_feed_after_reenable "FEED after re-enable" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq preen

echo "reset/boundary checks done"
