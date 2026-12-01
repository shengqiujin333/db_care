import subprocess, sqlite3, sys, os

ADB = r"D:/software/platform-tools-latest-windows/platform-tools/adb.exe"
SERIAL = "12f046690506"
PKG = "com.jinyuni.dengbei_care"
OUT = "D:/mypro/beiwo2/AIP/evidence/sw_alarm_episode_d2_a4_20261202"
db_local = os.path.join(OUT, "db_final.sqlite")
jrn_local = db_local + "-journal"
remote_db = "databases/bwtemperature_database1"

for remote, local in ((remote_db, db_local), (remote_db + "-journal", jrn_local)):
    r = subprocess.run([ADB, "-s", SERIAL, "exec-out", "run-as", PKG, "cat", remote],
                       capture_output=True)
    print("pull", remote, "rc=", r.returncode, "bytes=", len(r.stdout))
    with open(local, "wb") as fh:
        fh.write(r.stdout)

con = sqlite3.connect(db_local)
cur = con.cursor()
print("tables:", [row[0] for row in cur.execute("SELECT name FROM sqlite_master WHERE type='table'")])
cols = [d[1] for d in cur.execute("PRAGMA table_info(alarm_events)")]
print("alarm_events columns:", cols)
total = cur.execute("SELECT COUNT(*) FROM alarm_events").fetchone()[0]
print("alarm_events total:", total)
print("--- last 30 rows ---")
for row in cur.execute("SELECT * FROM alarm_events ORDER BY rowid DESC LIMIT 30"):
    print(row)
print("--- count by type ---")
for row in cur.execute("SELECT type, COUNT(*) FROM alarm_events GROUP BY type"):
    print(row)
con.close()
