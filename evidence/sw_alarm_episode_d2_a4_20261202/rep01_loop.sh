#!/bin/bash
# SW-REP-01 same-value injection loop (App reading level L1 via A-TEST).
# Injects key THRESHOLD|250|550 every ~180 s after the first fire, for >=20 min.
set -u
ADB="D:/software/platform-tools-latest-windows/platform-tools/adb.exe -s 12f046690506"
OUT="D:/mypro/beiwo2/AIP/evidence/sw_alarm_episode_d2_a4_20261202"
PKG="com.jinyuni.dengbei_care"
PID=$($ADB shell pidof $PKG | tr -d '\r')
echo "loop start $(date -u +%FT%TZ) app_pid=$PID" >> "$OUT/20_rep01_loop_control.txt"
for i in 2 3 4 5 6 7 8; do
  sleep 180
  NOW=$($ADB shell date +%s | tr -d '\r')
  $ADB shell am broadcast -n $PKG/.atest.TestFeedReceiver -a $PKG.atest.FEED \
    --es dev_id 6A002C00 --ei t_x10 250 --ei h_x10 550 --el time_sec $NOW \
    --es seq rep01-x$i >> "$OUT/20_rep01_loop_control.txt" 2>&1
  echo "inject x$i wall=$NOW host_utc=$(date -u +%FT%TZ)" >> "$OUT/20_rep01_loop_control.txt"
  sleep 3
  CURPID=$($ADB shell pidof $PKG | tr -d '\r')
  $ADB logcat -d -v time --pid=$CURPID > "$OUT/21_rep01_round_$i.app.log" 2>&1
  $ADB logcat -d -v time -s NotificationService:V AlarmSilencer:V > "$OUT/21_rep01_round_$i.sys.log" 2>&1
done
echo "loop end $(date -u +%FT%TZ)" >> "$OUT/20_rep01_loop_control.txt"
