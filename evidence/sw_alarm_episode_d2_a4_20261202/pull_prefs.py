import subprocess

ADB = r"D:/software/platform-tools-latest-windows/platform-tools/adb.exe"
r = subprocess.run([ADB, "-s", "12f046690506", "exec-out", "run-as", "com.jinyuni.dengbei_care",
                    "cat", "shared_prefs/MyPrefs.xml"], capture_output=True)
out = r"D:/mypro/beiwo2/AIP/evidence/sw_alarm_episode_d2_a4_20261202/63_prefs_final.txt"
with open(out, "wb") as fh:
    fh.write(r.stdout)
print("rc=", r.returncode, "bytes=", len(r.stdout), "stderr=", r.stderr.decode("utf-8", "replace")[:200])
