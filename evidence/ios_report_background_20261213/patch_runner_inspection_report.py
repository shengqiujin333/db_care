from pathlib import Path

p = Path('evidence/ios_local_data_20261202/run_mac_build_and_tests.py')
t = p.read_text(encoding='utf-8')

old = """            "  echo -n 'WindowTapSilencer symbols: '; nm -a \\"$BIN\\" 2>/dev/null | grep -c WindowTapSilencer; "
"""
new = """            "  echo -n 'WindowTapSilencer symbols: '; nm -a \\"$BIN\\" 2>/dev/null | grep -c WindowTapSilencer; "
            "  echo -n 'ReportCoordinator symbols: '; nm -a \\"$BIN\\" 2>/dev/null | grep -c ReportCoordinator; "
            "  echo -n 'AppDelegate symbols: '; nm -a \\"$BIN\\" 2>/dev/null | grep -c AppDelegate; "
            "  echo '--- background task ids ---'; plutil -extract BGTaskSchedulerPermittedIdentifiers json -o - \\"$APP/Info.plist\\"; echo; "
            "  echo '--- background modes ---'; plutil -extract UIBackgroundModes json -o - \\"$APP/Info.plist\\"; echo; "
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('inspection extended for report')
