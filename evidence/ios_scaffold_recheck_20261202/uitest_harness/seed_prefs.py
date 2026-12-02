import plistlib
import sys

path = sys.argv[1]
data = {
    "privacy_policy_accepted": True,
    "macid_name_map": '{"A1B2C3D4":"测试传感器"}',
}
with open(path, "wb") as f:
    plistlib.dump(data, f, fmt=plistlib.FMT_BINARY)
print("seeded", path)
