from pathlib import Path

# 有界等待改为同时兼容“回调在主线程”的实现，避免阻塞主线程导致超时误判。
p = Path('ios/AiShouHu/Platform/Alarm/AlarmController.swift')
t = p.read_text(encoding='utf-8')

old = """        let semaphore = DispatchSemaphore(value: 0)
        var accepted = false
        UNUserNotificationCenter.current().add(request) { error in
            accepted = error == nil
            if let error = error {
                AppLog.alarm.error(\"alarm notification add failed code=\\((error as NSError).code)\")
            }
            semaphore.signal()
        }
        if semaphore.wait(timeout: .now() + 1.0) == .timedOut {
            AppLog.alarm.error(\"alarm notification add timed out; treated as failed\")
            return false
        }
        return accepted
"""
new = """        let semaphore = DispatchSemaphore(value: 0)
        var accepted = false
        UNUserNotificationCenter.current().add(request) { error in
            accepted = error == nil
            if let error = error {
                AppLog.alarm.error(\"alarm notification add failed code=\\((error as NSError).code)\")
            }
            semaphore.signal()
        }
        guard waitForCallback(semaphore) else {
            AppLog.alarm.error(\"alarm notification add timed out; treated as failed\")
            return false
        }
        return accepted
"""
assert old in t
t = t.replace(old, new, 1)

old = """        if semaphore.wait(timeout: .now() + 1.0) == .timedOut {
            AppLog.alarm.error(\"alarm notification settings timed out\")
            return .notDetermined
        }
        return status
    }
"""
new = """        guard waitForCallback(semaphore) else {
            AppLog.alarm.error(\"alarm notification settings timed out\")
            return .notDetermined
        }
        return status
    }

    /// 有界等待系统回调：主线程上运行 RunLoop，避免回调派发到主线程时死等。
    private func waitForCallback(_ semaphore: DispatchSemaphore, timeout: TimeInterval = 1.0) -> Bool {
        if Thread.isMainThread {
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if semaphore.wait(timeout: .now()) == .success { return true }
                RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
            }
            return false
        }
        return semaphore.wait(timeout: .now() + timeout) == .success
    }
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

# D5 测试：半值向 +∞（Kotlin roundToInt）与一位小数不变。
p = Path('ios/Packages/AiShouHuCore/Tests/AiShouHuCoreTests/AlarmEpisodeTrackerTests.swift')
t = p.read_text(encoding='utf-8')
old = """        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(23.15), 232)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-0.5), -5)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(0), 0)
"""
new = """        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(23.15), 232)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-0.5), -5)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(0), 0)
        // Kotlin roundToInt 语义：半值向 +∞（Swift 默认远离 0 在负半值上不同）。
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-0.15), -1)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(0.15), 1)
        XCTAssertEqual(AlarmEpisodeTracker.quantizeX10(-1.5), -15)
"""
assert old in t
t = t.replace(old, new, 1)
p.write_text(t, encoding='utf-8', newline='\n')

print('wait helper + D5 tests patched')
