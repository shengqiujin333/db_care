#!/usr/bin/env bash
# APP-CI A-TEST validation matrix on Redmi 8A (12f046690506).
# Every step: clear logcat -> send one explicit-component broadcast -> dump logcat.
set -u
ADB="D:/software/platform-tools-latest-windows/platform-tools/adb.exe"
SERIAL="12f046690506"
EV="D:/mypro/beiwo2/AIP/evidence/android_controlled_reading_input_verify_20261202"
DEV="com.jinyuni.dengbei_care"
RCV="$DEV/.atest.TestFeedReceiver"
A_EN="$DEV.atest.ENABLE"
A_FEED="$DEV.atest.FEED"
SUMMARY="$EV/21_validation_matrix_summary.txt"
: > "$SUMMARY"

now() { $ADB -s "$SERIAL" shell date +%s | tr -d '\r'; }

step() { # step <id> <description> <broadcast args...>
  local id="$1"; shift
  local desc="$1"; shift
  $ADB -s "$SERIAL" logcat -c
  $ADB -s "$SERIAL" shell am broadcast -n "$RCV" "$@" > "$EV/21_${id}_broadcast.txt" 2>&1
  sleep 1.5
  $ADB -s "$SERIAL" logcat -d -v threadtime > "$EV/21_${id}_logcat.txt" 2>&1
  local feed
  feed=$(sed -n '/AtestFeed/p' "$EV/21_${id}_logcat.txt" | tr -d '\r')
  {
    echo "== $id: $desc"
    echo "   command: am broadcast -n $RCV $*"
    echo "   $(sed -n '1p' "$EV/21_${id}_broadcast.txt" | tr -d '\r')"
    echo "$feed" | sed 's/^/   /'
    echo
  } >> "$SUMMARY"
  echo "-- $id --"; echo "$feed"
}

# A. enable
NOW=$(now)
step A_enable "ATEST_ENABLE" -a "$A_EN"

# B. validation matrix
step B1_bad_dev_missing "missing dev_id" -a "$A_FEED" --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq bad1
step B2_bad_dev_short "dev_id 7 chars" -a "$A_FEED" --es dev_id 6A002C0 --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq bad2
step B3_bad_dev_nonhex "dev_id non-hex" -a "$A_FEED" --es dev_id 6A002C0G --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq bad3
step B4_unbound "unbound dev_id 12345678" -a "$A_FEED" --es dev_id 12345678 --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq unb1
step B5_missing_t "missing t_x10" -a "$A_FEED" --es dev_id 6A002C00 --ei h_x10 500 --el time_sec "$NOW" --es seq mt1
step B6_missing_h "missing h_x10" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --el time_sec "$NOW" --es seq mh1
step B7_t_low "t_x10=-401" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 -401 --ei h_x10 500 --el time_sec "$NOW" --es seq tl1
step B8_t_high "t_x10=1001" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 1001 --ei h_x10 500 --el time_sec "$NOW" --es seq th1
step B9_h_low "h_x10=-1" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 -1 --el time_sec "$NOW" --es seq hl1
step B10_h_high "h_x10=1001" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 1001 --el time_sec "$NOW" --es seq hh1
NOW=$(now)
step B11_time_old "time_sec=now-3601" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec $((NOW-3601)) --es seq tw1
step B12_time_future "time_sec=now+1" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec $((NOW+1)) --es seq tw2
NOW=$(now)
step B13_valid_default_time "valid, time_sec=now (guard off)" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec "$NOW" --es seq mvalid
step B14_decreasing "time_sec decreasing" -a "$A_FEED" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --el time_sec $((NOW-10)) --es seq mdec
NOW=$(now)
step B15_lowercase_dev "lowercase dev_id 6a002c00" -a "$A_FEED" --es dev_id 6a002c00 --ei t_x10 301 --ei h_x10 501 --el time_sec "$NOW" --es seq mlower
NOW=$(now)
step B16_wrong_extra_type "t_x10 sent as string abc" -a "$A_FEED" --es dev_id 6A002C00 --es t_x10 abc --ei h_x10 500 --el time_sec "$NOW" --es seq mtype
step B17_unknown_action "unknown action" -a "$DEV.atest.UNKNOWN" --es dev_id 6A002C00 --ei t_x10 300 --ei h_x10 500 --es seq unk1

echo "matrix done"
