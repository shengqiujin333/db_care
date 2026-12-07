from pathlib import Path

p = Path('ios/AiShouHu.xcodeproj/project.pbxproj')
t = p.read_text(encoding='utf-8')

anchor = '\t\tAB000000000000000000108C /* AlarmController.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB000000000000000000108B /* AlarmController.swift */; };\n'
assert anchor in t
t = t.replace(
    anchor,
    anchor + '\t\tAB0000000000000000001091 /* WindowTapSilencer.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB0000000000000000001090 /* WindowTapSilencer.swift */; };\n',
    1,
)

anchor = '\t\tAB000000000000000000108B /* AlarmController.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = AlarmController.swift; sourceTree = "<group>"; };\n'
assert anchor in t
t = t.replace(
    anchor,
    anchor + '\t\tAB0000000000000000001090 /* WindowTapSilencer.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = WindowTapSilencer.swift; sourceTree = "<group>"; };\n',
    1,
)

anchor = '\t\t\t\tAB000000000000000000108B /* AlarmController.swift */,\n'
assert anchor in t
t = t.replace(
    anchor,
    anchor + '\t\t\t\tAB0000000000000000001090 /* WindowTapSilencer.swift */,\n',
    1,
)

anchor = '\t\t\t\tAB000000000000000000108C /* AlarmController.swift in Sources */,\n'
assert anchor in t
t = t.replace(
    anchor,
    anchor + '\t\t\t\tAB0000000000000000001091 /* WindowTapSilencer.swift in Sources */,\n',
    1,
)

p.write_text(t, encoding='utf-8', newline='\n')
print('pbxproj window silencer')
