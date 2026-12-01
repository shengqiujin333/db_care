import zipfile, sys, re

# Scan APK dex bytes for test-entry and D2 markers. Read-only host check.
apk = sys.argv[1]
out = sys.argv[2]
markers = [
    b"com/jinyuni/dengbei_care/atest",
    b"TestFeedReceiver",
    b"AtestFeedCommand",
    b"com.jinyuni.dengbei_care.atest.ENABLE",
    b"com.jinyuni.dengbei_care.atest.FEED",
    b"ATEST_INGEST",
    b"lastAlarmTime",
    b"alarm_episode_",
    b"AlarmEpisodeStore",
    b"EPISODE_ALREADY_ALARMED",
    b"FLOOR_NOT_ELAPSED",
]
counts = {m: 0 for m in markers}
with zipfile.ZipFile(apk) as z:
    for name in z.namelist():
        if name.endswith(".dex") or name == "AndroidManifest.xml":
            data = z.read(name)
            for m in markers:
                counts[m] += data.count(m)
lines = [f"apk={apk}"] + [f"{m.decode()}={counts[m]}" for m in markers]
print("\n".join(lines))
with open(out, "w", encoding="utf-8") as fh:
    fh.write("\n".join(lines) + "\n")
