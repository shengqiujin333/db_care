import glob, os, sys, xml.etree.ElementTree as ET

def summarize(d):
    files = glob.glob(os.path.join(d, "TEST-*.xml"))
    suites = tests = failures = errors = skipped = 0
    for f in files:
        r = ET.parse(f).getroot()
        suites += 1
        tests += int(r.get("tests", 0))
        failures += int(r.get("failures", 0))
        errors += int(r.get("errors", 0))
        skipped += int(r.get("skipped", 0))
    return suites, tests, failures, errors, skipped

base = "D:/mypro/beiwo2/AIP/dengbei_care/app/build/test-results"
out_path = "D:/mypro/beiwo2/AIP/evidence/sw_alarm_episode_d2_a4_20261202/31_host_unit_test_summary.txt"
lines = []
for name in ("testDebugUnitTest", "testAtestUnitTest"):
    s = summarize(os.path.join(base, name))
    line = f"{name}: suites={s[0]} tests={s[1]} failures={s[2]} errors={s[3]} skipped={s[4]}"
    print(line)
    lines.append(line)
with open(out_path, "w", encoding="utf-8") as fh:
    fh.write("\n".join(lines) + "\n")
print("written", out_path)
