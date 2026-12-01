import sys

path = sys.argv[1]
total = 0
non_null = 0
for line in open(path, encoding="utf-8"):
    if "mCurrentVibration=" not in line:
        continue
    total += 1
    if "mCurrentVibration=null" not in line:
        non_null += 1
        print(line.rstrip())
print("samples_with_current_vibration_field=%d non_null=%d" % (total, non_null))
