from pathlib import Path

p = Path('ios/AiShouHu.xcodeproj/project.pbxproj')
t = p.read_text(encoding='utf-8')

build_entries = """\t\tAB00000000000000000010A1 /* AccountService.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB00000000000000000010A0 /* AccountService.swift */; };
\t\tAB00000000000000000010A3 /* AccountView.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB00000000000000000010A2 /* AccountView.swift */; };
\t\tAB00000000000000000010A5 /* CodeScannerView.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB00000000000000000010A4 /* CodeScannerView.swift */; };
\t\tAB00000000000000000010A7 /* DeviceDetailView.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB00000000000000000010A6 /* DeviceDetailView.swift */; };
\t\tAB00000000000000000010A9 /* SparklineView.swift in Sources */ = {isa = PBXBuildFile; fileRef = AB00000000000000000010A8 /* SparklineView.swift */; };
"""
anchor = "\t\tAB000000000000000000108E /* alarm.wav in Resources */ = {isa = PBXBuildFile; fileRef = AB000000000000000000108D /* alarm.wav */; };\n"
assert anchor in t
t = t.replace(anchor, anchor + build_entries, 1)

ref_entries = """\t\tAB00000000000000000010A0 /* AccountService.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = AccountService.swift; sourceTree = "<group>"; };
\t\tAB00000000000000000010A2 /* AccountView.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = AccountView.swift; sourceTree = "<group>"; };
\t\tAB00000000000000000010A4 /* CodeScannerView.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = CodeScannerView.swift; sourceTree = "<group>"; };
\t\tAB00000000000000000010A6 /* DeviceDetailView.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = DeviceDetailView.swift; sourceTree = "<group>"; };
\t\tAB00000000000000000010A8 /* SparklineView.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SparklineView.swift; sourceTree = "<group>"; };
"""
anchor = '\t\tAB0000000000000000001090 /* WindowTapSilencer.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = WindowTapSilencer.swift; sourceTree = "<group>"; };\n'
assert anchor in t
t = t.replace(anchor, anchor + ref_entries, 1)

# Detail group
group = """\t\tAB00000000000000000010AA /* Features/Detail */ = {
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\tAB00000000000000000010A6 /* DeviceDetailView.swift */,
\t\t\t);
\t\t\tpath = Detail;
\t\t\tsourceTree = "<group>";
\t\t};
"""
anchor = '\t\tAB000000000000000000103F /* Features/Home */ = {\n'
assert anchor in t
t = t.replace(anchor, group + anchor, 1)

# Features children
anchor = '\t\t\t\tAB000000000000000000103E /* Components */,\n'
assert anchor in t
t = t.replace(anchor, anchor + '\t\t\t\tAB00000000000000000010AA /* Features/Detail */,\n', 1)

# Home children
anchor = '\t\t\t\tAB0000000000000000001006 /* HomeView.swift */,\n'
assert anchor in t
t = t.replace(anchor, anchor + '\t\t\t\tAB00000000000000000010A8 /* SparklineView.swift */,\n', 1)

# Profile children
anchor = '\t\t\t\tAB0000000000000000001008 /* GatewaySettingsView.swift */,\n'
assert anchor in t
t = t.replace(anchor, anchor + '\t\t\t\tAB00000000000000000010A2 /* AccountView.swift */,\n\t\t\t\tAB00000000000000000010A4 /* CodeScannerView.swift */,\n', 1)

# Cloud children
anchor = '\t\t\t\tAB0000000000000000001081 /* UploadService.swift */,\n'
assert anchor in t
t = t.replace(anchor, anchor + '\t\t\t\tAB00000000000000000010A0 /* AccountService.swift */,\n', 1)

# Sources build phase
anchor = '\t\t\t\tAB0000000000000000001091 /* WindowTapSilencer.swift in Sources */,\n'
assert anchor in t
t = t.replace(
    anchor,
    anchor
    + '\t\t\t\tAB00000000000000000010A1 /* AccountService.swift in Sources */,\n'
    + '\t\t\t\tAB00000000000000000010A3 /* AccountView.swift in Sources */,\n'
    + '\t\t\t\tAB00000000000000000010A5 /* CodeScannerView.swift in Sources */,\n'
    + '\t\t\t\tAB00000000000000000010A7 /* DeviceDetailView.swift in Sources */,\n'
    + '\t\t\t\tAB00000000000000000010A9 /* SparklineView.swift in Sources */,\n',
    1,
)

p.write_text(t, encoding='utf-8', newline='\n')
print('pbxproj ui files added')
