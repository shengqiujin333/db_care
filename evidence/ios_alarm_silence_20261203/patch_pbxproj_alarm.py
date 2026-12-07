from pathlib import Path

p = Path('ios/AiShouHu.xcodeproj/project.pbxproj')
t = p.read_text(encoding='utf-8')

build_alarm = '\t\tAB000000000000000000108C /* AlarmController.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB000000000000000000108B /* AlarmController.swift */; };\n'
build_wav = '\t\tAB000000000000000000108E /* alarm.wav in Resources */ = {isa = PBXBuildFile; fileRef = AB000000000000000000108D /* alarm.wav */; };\n'
anchor = '\t\tAB0000000000000000001087 /* jd-ca.crt in Resources */ = {isa = PBXBuildFile; fileRef = AB0000000000000000001083 /* jd-ca.crt */; };\n'
assert anchor in t
t = t.replace(anchor, anchor + build_alarm + build_wav, 1)

ref_alarm = '\t\tAB000000000000000000108B /* AlarmController.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = AlarmController.swift; sourceTree = "<group>"; };\n'
ref_wav = '\t\tAB000000000000000000108D /* alarm.wav */ = {isa = PBXFileReference; lastKnownFileType = audio.wav; path = alarm.wav; sourceTree = "<group>"; };\n'
anchor2 = '\t\tAB0000000000000000001083 /* jd-ca.crt */ = {isa = PBXFileReference; lastKnownFileType = text; path = "jd-ca.crt"; sourceTree = "<group>"; };\n'
assert anchor2 in t
t = t.replace(anchor2, anchor2 + ref_alarm + ref_wav, 1)

group_alarm = '''\t\tAB000000000000000000108F /* Platform/Alarm */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\tAB000000000000000000108B /* AlarmController.swift */,
\t\t\t);
\t\t\tpath = Alarm;
\t\t\tsourceTree = "<group>";
\t\t};
'''
anchor3 = '''\t\tAB0000000000000000001088 /* Platform/MQTT */ = {
'''
assert anchor3 in t
t = t.replace(anchor3, group_alarm + anchor3, 1)

anchor4 = '\t\t\t\tAB0000000000000000001044 /* Background */,\n'
assert anchor4 in t
t = t.replace(anchor4, anchor4 + '\t\t\t\tAB000000000000000000108F /* Platform/Alarm */,\n', 1)

anchor5 = '\t\t\t\tAB0000000000000000001083 /* jd-ca.crt */,\n'
assert anchor5 in t
t = t.replace(anchor5, anchor5 + '\t\t\t\tAB000000000000000000108D /* alarm.wav */,\n', 1)

anchor6 = '\t\t\t\tAB0000000000000000001087 /* jd-ca.crt in Resources */,\n'
assert anchor6 in t
t = t.replace(anchor6, anchor6 + '\t\t\t\tAB000000000000000000108E /* alarm.wav in Resources */,\n', 1)

anchor7 = '\t\t\t\tAB0000000000000000001086 /* ReadingPipeline.swift in Sources */,\n'
assert anchor7 in t
t = t.replace(anchor7, anchor7 + '\t\t\t\tAB000000000000000000108C /* AlarmController.swift in Sources */,\n', 1)

p.write_text(t, encoding='utf-8')
print('pbxproj patched')
