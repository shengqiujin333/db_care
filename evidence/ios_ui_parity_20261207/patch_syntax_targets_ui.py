from pathlib import Path

p = Path('evidence/ios_local_data_20261202/check_swift_syntax.py')
t = p.read_text(encoding='utf-8')
old = '''    "ios/AiShouHu/Platform/Alarm/WindowTapSilencer.swift",
'''
new = '''    "ios/AiShouHu/Platform/Alarm/WindowTapSilencer.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/UI/UIParityRules.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UIParityRulesTests.swift",
    "ios/AiShouHu/Platform/Cloud/AccountService.swift",
    "ios/AiShouHu/Features/Profile/AccountView.swift",
    "ios/AiShouHu/Features/Profile/CodeScannerView.swift",
    "ios/AiShouHu/Features/Detail/DeviceDetailView.swift",
    "ios/AiShouHu/Features/Home/SparklineView.swift",
    "ios/AiShouHu/Features/Settings/SettingsView.swift",
    "ios/AiShouHu/Features/Profile/ProfileView.swift",
    "ios/AiShouHu/Features/Profile/SensorListView.swift",
    "ios/AiShouHu/Features/Profile/ReportView.swift",
    "ios/AiShouHu/Features/Home/HomeView.swift",
    "ios/AiShouHu/App/AppState.swift",
    "ios/AiShouHu/App/MainTabView.swift",
    "ios/AiShouHu/Platform/Preferences/PreferencesStore.swift",
    "ios/AiShouHu/Platform/Storage/LocalDataStore.swift",
    "ios/AiShouHu/Platform/Reading/ReadingPipeline.swift",
'''
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('syntax targets extended')
