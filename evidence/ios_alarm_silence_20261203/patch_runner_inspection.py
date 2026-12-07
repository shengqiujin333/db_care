from pathlib import Path

p = Path('evidence/ios_local_data_20261202/run_mac_build_and_tests.py')
t = p.read_text(encoding='utf-8')

old = """            "  echo -n 'db file literal: '; strings -a \\"$BIN\\" | grep -c '^bwtemperature_database1.sqlite$'; "
            "  echo '--- bundled CA ---'; ls -l \\"$APP/jd-ca.crt\\" 2>&1 | head -2; "
            "  echo -n 'ca bytes: '; wc -c < \\"$APP/jd-ca.crt\\" 2>/dev/null; "
"""
new = """            "  echo -n 'db file literal: '; strings -a \\"$BIN\\" | grep -c '^bwtemperature_database1.sqlite$'; "
            "  echo -n 'AlarmController symbols: '; nm -a \\"$BIN\\" 2>/dev/null | grep -c AlarmController; "
            "  echo -n 'AlarmSilenceController symbols: '; nm -a \\"$BIN\\" 2>/dev/null | grep -c AlarmSilenceController; "
            "  echo -n 'AlarmEpisodeTracker symbols: '; nm -a \\"$BIN\\" 2>/dev/null | grep -c AlarmEpisodeTracker; "
            "  echo -n 'WindowTapSilencer symbols: '; nm -a \\"$BIN\\" 2>/dev/null | grep -c WindowTapSilencer; "
            "  echo '--- bundled alarm sound ---'; ls -l \\"$APP/alarm.wav\\" 2>&1 | head -2; "
            "  echo -n 'alarm.wav bytes: '; wc -c < \\"$APP/alarm.wav\\" 2>/dev/null; "
            "  echo '--- bundled CA ---'; ls -l \\"$APP/jd-ca.crt\\" 2>&1 | head -2; "
            "  echo -n 'ca bytes: '; wc -c < \\"$APP/jd-ca.crt\\" 2>/dev/null; "
"""
assert old in t, 'anchor not found'
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('inspection extended')
