import sys
import zipfile

apk = sys.argv[1]
markers = [
    b"lastAlarmTime",
    b"AlarmEpisodeTracker",
    b"AlarmEpisodeStore",
    b"alarm_episode_",
    b"ATEST_INGEST",
    b"TestFeedReceiver",
    b"com/jinyuni/dengbei_care/atest",
    b"AlarmSilencer",
]
with zipfile.ZipFile(apk) as z:
    dex = [n for n in z.namelist() if n.endswith(".dex")]
    blobs = {n: z.read(n) for n in dex}
for m in markers:
    total = 0
    for n, b in blobs.items():
        total += b.count(m)
    print("%-40s %d" % (m.decode(), total))
print("dex files:", ", ".join(sorted(dex)))
