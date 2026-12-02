import plistlib
import sys

# Test fixture only: seed the app's UserDefaults before launch so the device-card
# placeholder path can be observed. Values mirror the documented preference keys.
path = sys.argv[1]
data = {
    "privacy_policy_accepted": True,
    "macid_name_map": '{"A1B2C3D4":"测试传感器"}',
}
with open(path, "wb") as fh:
    plistlib.dump(data, fh, fmt=plistlib.FMT_BINARY)
print("seeded fixture:", path)
