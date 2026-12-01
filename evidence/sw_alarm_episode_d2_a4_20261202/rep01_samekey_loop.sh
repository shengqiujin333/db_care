#!/bin/bash
# SW-REP-01 same-value cycle loop, current build, real-cache key injected at App reading level.
# First fire is triggered manually before this loop; this loop only repeats the same key every ~180 s.
set -u
ADB="D:/software/platform-tools-latest-windows/platform-tools/adb.exe -s 12f046690506"
OUT="D:/mypro/beiwo2/AIP/evidence/sw_alarm_episode_d2_a4_20261202"
PKG="com.jinyuni.dengbei_care"
T=${1:?t_x10}
H=${2:?h_x10}
TAG=${3:-samekey}
PID=$($ADB shell pidof $PKG | tr -d '\r')
echo "loop start $(date -u +%FT%TZ) app_pid=$PID key=THRESHOLD|$T|$H" >> "$OUT/25_rep01_loop2_control.txt"
for i in 1 2 3 4 5 6 7; do
  sleep 180
  NOW=$($ADB shell date +%s | tr -d '\r')
  $ADB shell am broadcast -n $PKG/.atest.TestFeedReceiver -a $PKG.atest.FEED \
    --es dev_id 6A002C00 --ei t_x10 $T --ei h_x10 $H --el time_sec $NOW \
    --es seq ${TAG}-$i >> "$OUT/25_rep01_loop2_control.txt" 2>&1
  echo "inject $TAG-$i wall=$NOW host_utc=$(date -u +%FT%TZ)" >> "$OUT/25_rep01_loop2_control.txt"
  sleep 3
  CURPID=$($ADB shell pidof $PKG | tr -d '\r')
  $ADB logcat -d -v time --pid=$CURPID > "$OUT/26_rep01_loop2_round_$i.app.log" 2>&1
  $ADB logcat -d -v time -s NotificationService:V > "$OUT/26_rep01_loop2_round_$i.sys.log" 2>&1
  $ADB shell dumpsys vibrator > "$OUT/26_rep01_loop2_round_$i.vibrator.txt" 2>&1
done
echo "loop end $(date -u +%FT%TZ)" >> "$OUT/25_rep01_loop2_control.txt"
