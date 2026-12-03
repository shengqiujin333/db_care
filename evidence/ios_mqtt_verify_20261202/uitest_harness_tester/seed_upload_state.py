#!/usr/bin/env python3
"""Seed simulator app state for the upload integration test.

Creates the prefs plist and a v3 SQLite database directly in the app container
(no app launch before seeding), sets a running guard + test-only phone, and
inserts one pending upload row.
"""
import datetime
import os
import plistlib
import sqlite3
import sys

TEST_PHONE = "00000000000"

FIRST_RUN = {
    "tempdrop": "2", "humdrop": "0.1", "tempmax": "35", "tempmin": "29",
    "hummax": "75", "hummin": "40", "guardtime": "8", "delayalarm": "10",
    "dengbeialarm": "1", "yuzhialarm": "1", "zhendongalarm": "1",
    "xianglingalarm": "1", "report_time": "07:00",
}

SCHEMA = """
CREATE TABLE IF NOT EXISTS temperature (
  time INTEGER, device_id TEXT, temperature REAL, humidity REAL,
  PRIMARY KEY(time, device_id));
CREATE TABLE IF NOT EXISTS alarm_events (
  id INTEGER PRIMARY KEY AUTOINCREMENT, time INTEGER, device_id TEXT,
  type TEXT, message TEXT);
CREATE INDEX IF NOT EXISTS idx_temperature_device ON temperature(device_id, time);
CREATE INDEX IF NOT EXISTS idx_alarm_device ON alarm_events(device_id, time);
CREATE TABLE IF NOT EXISTS pending_uploads (
  device_id TEXT, time INTEGER, temperature REAL, humidity REAL,
  attempts INTEGER DEFAULT 0, next_attempt_at INTEGER DEFAULT 0,
  PRIMARY KEY(device_id, time));
CREATE INDEX IF NOT EXISTS idx_pending_uploads_next ON pending_uploads(next_attempt_at);
PRAGMA user_version = 3;
"""


def main():
    if len(sys.argv) not in (2, 3):
        print("usage: seed_upload_state.py <app-data-container> [running|stopped|no-phone|short-guard|1010]",
              file=sys.stderr)
        return 2
    container = sys.argv[1]
    mode = sys.argv[2] if len(sys.argv) == 3 else "running"

    prefs_dir = os.path.join(container, "Library", "Preferences")
    os.makedirs(prefs_dir, exist_ok=True)
    prefs_path = os.path.join(prefs_dir, "com.jinyuni.aishouhu.plist")
    data = {}
    if os.path.exists(prefs_path):
        try:
            with open(prefs_path, "rb") as fh:
                data = plistlib.load(fh)
        except Exception:
            data = {}
    for key, value in FIRST_RUN.items():
        data[key] = value
    now = datetime.datetime.now()
    if mode == "stopped":
        finish = "2000-01-01 00:00:00"
        measure_state = "starting"
        phone = TEST_PHONE
    elif mode == "no-phone":
        finish = (now + datetime.timedelta(hours=8)).strftime("%Y-%m-%d %H:%M:%S")
        measure_state = "stopping"
        phone = ""
    elif mode == "short-guard":
        finish = (now + datetime.timedelta(seconds=75)).strftime("%Y-%m-%d %H:%M:%S")
        measure_state = "stopping"
        phone = TEST_PHONE
    elif mode == "1010":
        finish = "2000-01-01 00:00:00"
        measure_state = "starting"
        phone = TEST_PHONE
        data["mac_addr"] = "1010AABBCCDD"
        data["gateway_peripheral_identifier"] = "00000000-0000-0000-0000-000000000000"
        data["gateway_peripheral_name"] = "SYNTHETIC-GW"
    else:
        finish = (now + datetime.timedelta(hours=8)).strftime("%Y-%m-%d %H:%M:%S")
        measure_state = "stopping"
        phone = TEST_PHONE
    data["privacy_policy_accepted"] = True
    data["registerphone"] = phone
    data["measure_state"] = measure_state
    data["finish_guard_time"] = finish
    data["isFirstRun"] = True
    with open(prefs_path, "wb") as fh:
        plistlib.dump(data, fh, fmt=plistlib.FMT_BINARY)
    print("prefs_seeded", prefs_path, "mode", mode)
    print("finish_guard_time", finish, "measure_state", measure_state, "phone_set", bool(phone))

    db_dir = os.path.join(container, "Library", "Application Support", "AiShouHu")
    os.makedirs(db_dir, exist_ok=True)
    db_path = os.path.join(db_dir, "bwtemperature_database1.sqlite")
    conn = sqlite3.connect(db_path)
    try:
        conn.executescript(SCHEMA)
        conn.execute(
            "INSERT OR REPLACE INTO pending_uploads "
            "(device_id, time, temperature, humidity, attempts, next_attempt_at) "
            "VALUES (?, ?, ?, ?, 0, 0)",
            ("01020304", 1_700_000_000, 23.1, 50.0),
        )
        conn.commit()
        count = conn.execute("SELECT COUNT(*) FROM pending_uploads").fetchone()[0]
        version = conn.execute("PRAGMA user_version").fetchone()[0]
    finally:
        conn.close()
    print("db_seeded", db_path, "user_version", version, "pending_rows", count)
    return 0


if __name__ == "__main__":
    sys.exit(main())
