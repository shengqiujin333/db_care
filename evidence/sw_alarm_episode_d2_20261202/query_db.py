import sqlite3
import sys

path = sys.argv[1]
con = sqlite3.connect(path)
cur = con.cursor()
print("tables:", [r[0] for r in cur.execute(
    "select name from sqlite_master where type='table' order by name")])
for t in ("alarm_events",):
    try:
        cols = [r[1] for r in cur.execute("pragma table_info(%s)" % t)]
        print("\n%s columns:" % t, cols)
        rows = list(cur.execute("select * from %s order by rowid" % t))
        print("%s rows: %d" % (t, len(rows)))
        for r in rows:
            print(r)
    except Exception as e:
        print(t, "error:", e)
try:
    cols = [r[1] for r in cur.execute("pragma table_info(temperature)")]
    print("\ntemperature columns:", cols)
    rows = list(cur.execute("select * from temperature order by rowid desc limit 12"))
    print("latest temperature rows:", len(rows))
    for r in rows:
        print(r)
except Exception as e:
    print("temperature error:", e)
con.close()
