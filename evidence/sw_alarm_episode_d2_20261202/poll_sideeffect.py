#!/usr/bin/env python3
"""SW-REP-01 side-effect poller.

Read-only dumpsys poll: records current vibration and app media/audio state
every 15 s for the requested duration so a second ordinary alarm side effect
would be visible with a wall-clock timestamp.
"""
import subprocess
import sys
import time
from datetime import datetime

ADB = r"D:/software/platform-tools-latest-windows/platform-tools/adb.exe"
SERIAL = "12f046690506"
OUT = r"D:/mypro/beiwo2/AIP/evidence/sw_alarm_episode_d2_20261202/30_sideeffect_poll.txt"


def adb(*args):
    return subprocess.run(
        [ADB, "-s", SERIAL, *args], capture_output=True, text=True, timeout=60
    ).stdout


def main():
    duration = float(sys.argv[1]) if len(sys.argv) > 1 else 1800.0
    deadline = time.time() + duration
    with open(OUT, "a", encoding="utf-8") as f:
        while time.time() < deadline:
            vib = adb("shell", "dumpsys", "vibrator")
            cur = ""
            for line in vib.splitlines():
                s = line.strip()
                if s.startswith("mCurrentVibration="):
                    cur = s
                    break
            audio = adb("shell", "dumpsys", "audio")
            mp = [l.strip() for l in audio.splitlines()
                  if "com.jinyuni.dengbei_care" in l or "state:started" in l or "state:paused" in l]
            now = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            f.write("%s | %s | audio:%s\n" % (now, cur, " ; ".join(mp[:4])))
            f.flush()
            time.sleep(15)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
