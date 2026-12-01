import glob
import os
import sys
import xml.etree.ElementTree as ET

base = sys.argv[1] if len(sys.argv) > 1 else "app/build/test-results/testDebugUnitTest"
files = sorted(glob.glob(os.path.join(base, "*.xml")))
suites = tests = fails = errors = skipped = 0
rows = []
for f in files:
    r = ET.parse(f).getroot()
    suites += 1
    t = int(r.get("tests", 0))
    fa = int(r.get("failures", 0))
    er = int(r.get("errors", 0))
    sk = int(r.get("skipped", 0))
    tests += t
    fails += fa
    errors += er
    skipped += sk
    rows.append((r.get("name", os.path.basename(f)), t, fa, er, sk))

print("suites=%d tests=%d failures=%d errors=%d skipped=%d" % (suites, tests, fails, errors, skipped))
for name, t, fa, er, sk in rows:
    if "AlarmEpisode" in name or fa or er or sk:
        print("%s tests=%d fail=%d err=%d skip=%d" % (name, t, fa, er, sk))
