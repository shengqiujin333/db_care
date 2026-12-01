#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Read-only query of a pulled bwtemperature_database1 snapshot."""
import sqlite3
import sys

db = sys.argv[1]
con = sqlite3.connect("file:%s?mode=ro" % db, uri=True)
cur = con.cursor()
print("== tables ==")
for (name,) in cur.execute("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name"):
    print(" ", name)
print("== temperature rows ==")
try:
    print(" count=", cur.execute("SELECT COUNT(*) FROM temperature").fetchone()[0])
    print(" range=", cur.execute("SELECT MIN(time), MAX(time) FROM temperature").fetchone())
    print(" per-device=", cur.execute("SELECT device_id, COUNT(*), MIN(time), MAX(time) FROM temperature GROUP BY device_id").fetchall())
    print(" latest 15 (time,dev,t,h):")
    for row in cur.execute("SELECT time, device_id, temperature, humidity FROM temperature ORDER BY time DESC LIMIT 15"):
        print("   ", row)
except Exception as e:
    print(" temperature query failed:", e)
print("== alarm_events ==")
try:
    print(" count=", cur.execute("SELECT COUNT(*) FROM alarm_events").fetchone()[0])
    print(" latest 20 (time,dev,type,msg):")
    for row in cur.execute("SELECT time, device_id, type, message FROM alarm_events ORDER BY id DESC LIMIT 20"):
        print("   ", row)
except Exception as e:
    print(" alarm_events query failed:", e)
print("== pending_uploads ==")
try:
    print(" count=", cur.execute("SELECT COUNT(*) FROM pending_uploads").fetchone()[0])
    for row in cur.execute("SELECT device_id, time, temperature, humidity, attempts FROM pending_uploads ORDER BY time DESC LIMIT 15"):
        print("   ", row)
except Exception as e:
    print(" pending_uploads query failed:", e)
con.close()
