from pathlib import Path

p = Path('ios/AiShouHu.xcodeproj/project.pbxproj')
t = p.read_text(encoding='utf-8')

anchor = '\t\tAB00000000000000000010A9 /* SparklineView.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB00000000000000000010A8 /* SparklineView.swift */; };\n'
assert anchor in t
t = t.replace(
    anchor,
    anchor
    + '\t\tAB00000000000000000010B1 /* ReportCoordinator.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB00000000000000000010B0 /* ReportCoordinator.swift */; };\n'
    + '\t\tAB00000000000000000010B3 /* AppDelegate.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB00000000000000000010B2 /* AppDelegate.swift */; };\n',
    1,
)

anchor = '\t\tAB00000000000000000010A8 /* SparklineView.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SparklineView.swift; sourceTree = "<group>"; };\n'
assert anchor in t
t = t.replace(
    anchor,
    anchor
    + '\t\tAB00000000000000000010B0 /* ReportCoordinator.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ReportCoordinator.swift; sourceTree = "<group>"; };\n'
    + '\t\tAB00000000000000000010B2 /* AppDelegate.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = AppDelegate.swift; sourceTree = "<group>"; };\n',
    1,
)

group = """\t\tAB00000000000000000010B4 /* Platform/Report */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\tAB00000000000000000010B0 /* ReportCoordinator.swift */,
\t\t\t);
\t\t\tpath = Report;
\t\t\tsourceTree = "<group>";
\t\t};
"""
anchor = '\t\tAB000000000000000000108A /* Platform/Reading */ = {\n'
assert anchor in t
t = t.replace(anchor, group + anchor, 1)

anchor = '\t\t\t\tAB000000000000000000108A /* Platform/Reading */,\n'
assert anchor in t
t = t.replace(anchor, anchor + '\t\t\t\tAB00000000000000000010B4 /* Platform/Report */,\n', 1)

anchor = '\t\t\t\tAB000000000000000000100D /* BackgroundTaskIdentifiers.swift */,\n'
assert anchor in t
t = t.replace(anchor, anchor + '\t\t\t\tAB00000000000000000010B2 /* AppDelegate.swift */,\n', 1)

anchor = '\t\t\t\tAB00000000000000000010A9 /* SparklineView.swift in Sources */,\n'
assert anchor in t
t = t.replace(
    anchor,
    anchor
    + '\t\t\t\tAB00000000000000000010B1 /* ReportCoordinator.swift in Sources */,\n'
    + '\t\t\t\tAB00000000000000000010B3 /* AppDelegate.swift in Sources */,\n',
    1,
)

p.write_text(t, encoding='utf-8', newline='\n')
print('pbxproj report files added')
