from pathlib import Path

p = Path('evidence/ios_local_data_20261202/check_swift_syntax.py')
t = p.read_text(encoding='utf-8')

old = '''    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadStatusTests.swift",
'''
new = '''    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/UploadStatusTests.swift",

    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEvaluator.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEpisodeTracker.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmEpisodeStore.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmNotification.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Alarm/AlarmSilenceController.swift",
    "ios/Packages/AiShouHuCore/Sources/AiShouHuCore/Reading/ReadingProcessingPipeline.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEvaluatorTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEpisodeTrackerTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEpisodeStoreTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmNotificationTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmSilenceControllerTests.swift",
    "ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/ReadingProcessingPipelineTests.swift",
    "ios/AiShouHu/Platform/Alarm/AlarmController.swift",
    "ios/AiShouHu/Platform/Alarm/WindowTapSilencer.swift",
'''
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')
print('syntax targets extended')
