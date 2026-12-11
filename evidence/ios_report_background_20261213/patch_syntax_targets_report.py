from pathlib import Path

p = Path('evidence/ios_local_data_20261202/check_swift_syntax.py')
t = p.read_text(encoding='utf-8')
old = '    "ios/AiShouHu/Platform/Reading/ReadingPipeline.swift",\n'
new = old + (
    '    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Report/ReportWindow.swift",\n'
    '    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReportWindowTests.swift",\n'
    '    "ios/AiShouHu/Platform/Report/ReportCoordinator.swift",\n'
    '    "ios/AiShouHu/Platform/Background/AppDelegate.swift",\n'
)
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('targets added')
