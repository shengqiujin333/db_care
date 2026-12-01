package com.jinyuni.dengbei_care.verification

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-3（D4 / D6-a / D6-b）诊断实现的静态核查。
 *
 * 本用例只读取源码/清单文本，不做真机判定。断言覆盖任务声明的宿主机核查项：
 *  1. 四条开关写入路径（首次默认值 / 全局保存 / 单设备保存 / 设备从全局初始化）都有审计调用；
 *  2. 主源集里不存在第二个未经审计的 `zhendongalarm`/`xianglingalarm` 写入点；
 *  3. 审计只观察：不写 prefs、不带凭据/整份 prefs、不新增权限；
 *  4. `sendAlarmNotification` 不再有“通知不可用即静默 return”的无日志路径，且 notify 前后有
 *     `activeNotifications` 审计与异常记录；
 *  5. 每个 BLE 读取周期输出一行 `BleCycleSummary`，且重试次数/超时/MTU 请求/门控未被改动；
 *  6. 报警业务规则（阈值、episode floor、紧急 65 ℃）未被诊断改动。
 */
class AlarmDiagnosticsItem003VerificationTest {

    // ---------- 1. 四条写入路径 ----------

    @Test
    fun firstRunDefaultsWriteIsAudited() {
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/MainActivity.kt")
        val block = block(text, "fun setupDefaultPreferences(")
        assertTrue("首次默认值必须审计", block.contains("PrefsAudit.recordChanges("))
        assertTrue(block.contains("PrefsAudit.CALLER_FIRST_RUN_DEFAULTS"))
        assertTrue(block.contains("PrefsAudit.SCOPE_GLOBAL"))
        // 默认值本身不得被改动
        listOf(
            "putString(\"zhendongalarm\", \"1\")",
            "putString(\"xianglingalarm\", \"1\")",
            "putString(\"tempmin\", \"29\")",
            "putString(\"tempmax\", \"35\")",
            "putBoolean(\"isFirstRun\", true)"
        ).forEach { assertTrue("默认写入被改动: $it", block.contains(it)) }
        // 审计必须是“写前快照”，不能写后读取旧值
        assertTrue(block.indexOf("PrefsAudit.snapshot(") < block.indexOf("sharedPreferences.edit().apply {"))
    }

    @Test
    fun dashboardGlobalSaveIsAudited() {
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/ui/dashboard/DashboardFragment.kt")
        val block = block(text, "private fun saveCurrentValues()")
        assertTrue(block.contains("PrefsAudit.CALLER_DASHBOARD_GLOBAL_SAVE"))
        assertTrue(block.contains("PrefsAudit.snapshot("))
        assertTrue(block.contains(".putString(\"zhendongalarm\", zhendongalarmflag)"))
        assertTrue(block.contains(".putString(\"xianglingalarm\", xianglingalarmflag)"))
        // 校验逻辑与提示保持不变
        assertTrue(block.contains("if (!isValidInput(tempdropdata)"))
        assertTrue(block.contains("Toast.makeText(ctx, \"已保存全局默认参数\""))
    }

    @Test
    fun dashboardDeviceSaveIsAudited() {
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/ui/dashboard/DashboardFragment.kt")
        val block = block(text, "private fun saveCurrentValues()")
        assertTrue(block.contains("PrefsAudit.CALLER_DASHBOARD_DEVICE_SAVE"))
        assertTrue(block.contains("DeviceParamsBook.set(ctx, devId, \"zhendongalarm\", zhendongalarmflag)"))
        assertTrue(block.contains("DeviceParamsBook.set(ctx, devId, \"xianglingalarm\", xianglingalarmflag)"))
        assertTrue(block.contains("PrefsAudit.deviceScope(devId)"))
    }

    @Test
    fun deviceInitFromGlobalIsAudited() {
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/DeviceParamsBook.kt")
        val block = block(text, "fun initFromGlobalIfAbsent(")
        assertTrue(block.contains("PrefsAudit.CALLER_DEVICE_INIT_FROM_GLOBAL"))
        assertTrue(block.contains("PrefsAudit.deviceScope(devId)"))
        assertTrue(block.contains("PrefsAudit.recordChanges("))
        // 初始化条件与复制规则不变
        assertTrue(block.contains("if (hasAnyParams(context, devId)) return"))
        assertTrue(block.contains("PARAMS.forEach { param ->"))
    }

    // ---------- 2. 不存在未审计的写入点 ----------

    @Test
    fun noUnauditedAlarmSwitchWriterInMainSources() {
        val main = projectFile("app/src/main")
        val writerPattern = Regex("putString\\(\\s*\"(zhendongalarm|xianglingalarm)\"|" +
                "set\\(\\s*ctx,\\s*devId,\\s*\"(zhendongalarm|xianglingalarm)\"|" +
                "putString\\(makeKey\\(devId, param\\)")
        val offenders = mutableListOf<String>()
        val audited = mutableListOf<String>()
        main.walkTopDown()
            .filter { it.isFile && it.extension == "kt" }
            .forEach { file ->
                val text = withoutComments(file.readText())
                if (writerPattern.containsMatchIn(text) && text.contains("\"zhendongalarm\"")) {
                    if (text.contains("PrefsAudit")) audited += file.name else offenders += file.path
                }
            }
        assertEquals("存在未审计的报警开关写入点: $offenders", emptyList<String>(), offenders)
        assertTrue(
            "至少应有三处文件级审计（MainActivity / DashboardFragment / DeviceParamsBook）: $audited",
            audited.containsAll(listOf("MainActivity.kt", "DashboardFragment.kt", "DeviceParamsBook.kt"))
        )
    }

    @Test
    fun auditCodeNeverWritesPreferencesOrReadsCredentials() {
        val audit = code("app/src/main/java/com/jinyuni/dengbei_care/diag/PrefsAudit.kt")
        listOf("putString", "putBoolean", ".edit()", "commit(", "\"mac_addr\"", "phone", "password")
            .forEach { forbidden ->
                assertFalse("PrefsAudit 不得出现 $forbidden", audit.contains(forbidden))
            }
        // 只允许两个审计键与脱敏 token
        assertTrue(audit.contains("listOf(\"zhendongalarm\", \"xianglingalarm\")"))
        assertTrue(audit.contains("non01(len="))
        assertTrue(audit.contains("catch (t: Throwable)"))
    }

    @Test
    fun diagnosticsDeclareNoPermissionsAndManifestAddsNoPrivilegedPermission() {
        val diagDir = projectFile("app/src/main/java/com/jinyuni/dengbei_care/diag")
        diagDir.walkTopDown().filter { it.isFile }.forEach { file ->
            val text = withoutComments(file.readText())
            assertFalse("${file.name} 不得声明权限", text.contains("uses-permission"))
        }
        val manifest = projectFile("app/src/main/AndroidManifest.xml").readText()
        listOf(
            "PACKAGE_USAGE_STATS",
            "BIND_NOTIFICATION_LISTENER_SERVICE",
            "DUMP",
            "READ_LOGS",
            "WRITE_SECURE_SETTINGS",
            "MANAGE_APP_OPS_MODES",
            "SYSTEM_ALERT_WINDOW",
            "ACCESS_NOTIFICATION_POLICY"
        ).forEach { p ->
            assertFalse("诊断不得新增特权权限 $p", manifest.contains(p))
        }
        assertTrue(manifest.contains("android.permission.POST_NOTIFICATIONS"))
    }

    // ---------- 3. 通知投递审计 ----------

    @Test
    fun sendAlarmNotificationHasNoSilentReturn() {
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt")
        val block = block(text, "private fun sendAlarmNotification(")
        assertFalse(
            "“通知不可用即静默 return”必须被移除",
            block.contains("if (!nm.areNotificationsEnabled()) return")
        )
        assertTrue(block.contains("NotificationAudit.capture(ctx, nm)"))
        assertTrue(block.contains("NotificationAudit.logPreflight("))
        assertTrue(block.contains("NotificationAudit.logSkip("))
        assertTrue(block.contains("NotificationAudit.logPosted("))
        assertTrue(block.contains("NotificationAudit.logError("))
        // 门控仍是“通知总开关”，不改用户可见行为
        assertTrue(block.contains("if (!audit.notifyAllowed)"))
        // notify 前记录 active，notify 后（立即 + 延迟）复读
        assertTrue(block.indexOf("val activeBefore = NotificationAudit.active(") <
                block.indexOf("nm.notify(devId.hashCode(), notification)"))
        assertTrue(block.contains("\"immediate\""))
        assertTrue(block.contains("\"delayed_800ms\""))
        // 渠道/通知 id/标题文案不变
        assertTrue(block.contains("NotificationCompat.Builder(ctx, \"alarm_channel\")"))
        assertTrue(block.contains("val notifyId = devId.hashCode()"))
    }

    @Test
    fun notificationAuditReportsChannelPermissionAndActiveState() {
        val audit = code("app/src/main/java/com/jinyuni/dengbei_care/diag/NotificationAudit.kt")
        listOf(
            "areNotificationsEnabled",
            "getNotificationChannel",
            "POST_NOTIFICATIONS",
            "activeNotifications",
            "IMPORTANCE_NONE",
            "notify_error"
        ).forEach { assertTrue("NotificationAudit 缺少 $it", audit.contains(it)) }
        // 不得绕过系统限制：不修改渠道/不开启权限
        listOf("createNotificationChannel", "IMPORTANCE_HIGH", "requestPermissions", "AppOps")
            .forEach { assertFalse("NotificationAudit 不得出现 $it", audit.contains(it)) }
    }

    // ---------- 4. BLE 周期汇总 ----------

    @Test
    fun everyBleCycleEmitsOneSummary() {
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt")
        val block = block(text, "private suspend fun connectToBluetoothDevice()")
        assertTrue(block.contains("val cycle = BleCycleTracker()"))
        assertTrue(block.contains("BleCycleSummary.emit(cycle.summary())"))
        assertTrue("汇总必须在 finally 中输出（含早退/异常）", block.contains("finally"))
        assertEquals(
            "每个读取入口只允许一次汇总输出",
            1,
            Regex("BleCycleSummary\\.emit\\(").findAll(text).count()
        )
        val cycle = block(text, "private suspend fun readCycle(cycle: BleCycleTracker)")
        assertTrue(cycle.contains("cycle.onAttempt()"))
        assertTrue(cycle.contains("connectAndReadData(device, cycle)"))
        assertTrue(cycle.contains("setCycleStatus(cycle, \"CONNECT_FAILED\""))
    }

    @Test
    fun bleRetryTimeoutAndMtuAreUnchanged() {
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt")
        val cycle = block(text, "private suspend fun readCycle(cycle: BleCycleTracker)")
        // 重试次数/间隔/超时保持既有值（A-3 不改重试策略）
        assertTrue(cycle.contains("val maxAttempts = 5"))
        assertTrue(cycle.contains("val retryDelay = 2000L"))
        assertTrue(cycle.contains("withTimeout(18000L)"))
        assertTrue(text.contains("requestMtu(240)"))
        assertTrue(text.contains("withTimeout(16_000)"))
        // 读取门控/守卫调用顺序仍在
        assertTrue(cycle.contains("GatewayReadGuard.capacityVerdict(boundCount)"))
        assertTrue(cycle.contains("if (isBluetoothBusy())"))
        assertTrue(text.contains("GatewayReadGuard.mtuVerdict(negotiatedMtu, expectedDevices)"))
        assertTrue(text.contains("GatewayReadGuard.lengthVerdict(size, parsed.devCount)"))
    }

    @Test
    fun successAndPlaceholderPathsFeedCycleFinalState() {
        // EV-SW-ALM-DIAG-20261202 §5/§8.1：接线级断言——生产成功路径（含全占位）必须把终态
        // 写入本周期 tracker，不允许只更新首页链路条（那样 final 会残留在 CONNECTING）。
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt")
        val samples = block(text, "private fun processBleSamples(")
        assertTrue("processBleSamples 必须接收本周期 tracker", samples.contains("cycle: BleCycleTracker"))
        assertEquals(
            "DATA_OK/GATEWAY_NO_DATA 两条终态都必须写入 tracker",
            2,
            Regex("setCycleStatus\\(cycle, linkStatus\\.code\\.name, linkStatus\\.text\\)")
                .findAll(samples).count()
        )
        assertFalse("processBleSamples 内不得绕过 tracker 直接 setLinkStatus", samples.contains("setLinkStatus("))
        assertTrue(samples.contains("GATEWAY_NO_DATA"))
        // 生产调用点（onCharacteristicRead 成功分支）必须传入本周期 tracker
        assertTrue(text.contains("processBleSamples(parsed, size, cycle)"))
        assertEquals(
            "processBleSamples 只允许 1 处声明 + 1 处生产调用点",
            2,
            Regex("processBleSamples\\(").findAll(text).count()
        )
        // 解析/处理异常路径也必须有终态，不得无声退出
        assertTrue(text.contains("cycle.onLinkState(GatewayReadState.Code.READ_INVALID.name)"))
    }

    @Test
    fun trackerNeverEmitsTransientStateAsFinal() {
        val diag = code("app/src/main/java/com/jinyuni/dengbei_care/diag/BleCycleSummary.kt")
        assertTrue(diag.contains("val TRANSIENT_STATES: Set<String> = setOf(\"CONNECTING\")"))
        assertTrue(diag.contains("fun isTerminalState("))
        assertTrue("累加器写入必须过滤中间态", diag.contains("if (BleCycleSummary.isTerminalState(state))"))
        // BLE 回调线程写入、读取协程汇总：字段必须保证跨线程可见
        assertTrue(diag.contains("@Volatile"))
    }

    @Test
    fun summaryCapturesFrameMetadataInReadCallback() {
        val text = code("app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt")
        assertTrue(text.contains("cycle.onValueSize(size)"))
        assertTrue(text.contains("cycle.onDevCount(parsed.devCount)"))
        assertTrue(text.contains("cycle.onMtu(negotiatedMtu)"))
        val diag = code("app/src/main/java/com/jinyuni/dengbei_care/diag/BleCycleSummary.kt")
        listOf("attempts", "final=", "elapsedMs", "mtu=", "valueSize=", "devCount=")
            .forEach { assertTrue("汇总行缺少字段 $it", diag.contains(it)) }
    }

    // ---------- 5. 业务规则未改 ----------

    @Test
    fun alarmRulesAndGuardSemanticsAreUnchanged() {
        val evaluator = code("app/src/main/java/com/jinyuni/dengbei_care/telemetry/AlarmEvaluator.kt")
        assertTrue(evaluator.contains("65.0"))
        assertTrue(evaluator.contains("MSG_THRESHOLD"))
        val tracker = code("app/src/main/java/com/jinyuni/dengbei_care/telemetry/AlarmEpisodeTracker.kt")
        assertTrue("900 s 副作用 floor 必须保持", tracker.contains("SIDE_EFFECT_FLOOR_MS: Long = 900_000L"))
        val service = code("app/src/main/java/com/jinyuni/dengbei_care/MqtttService.kt")
        // 守护门控语义与紧急路径保持
        assertTrue(service.contains("guardOn = homeViewModel.startData.value == 1"))
        assertTrue(service.contains("if (!vibrateWanted && !ringWanted)"))
        assertTrue(service.contains("AlarmEmergent = verdict.outcome == AlarmEvaluator.Outcome.EMERGENCY"))
    }

    // ---------- helpers ----------

    private fun projectFile(relative: String): File {
        val candidates = listOf(File(relative), File("../$relative"), File("../$relative".removePrefix("../")))
        return candidates.firstOrNull { it.exists() }
            ?: error("not found: $relative (cwd=${File(".").absolutePath})")
    }

    private fun code(relative: String): String = withoutComments(projectFile(relative).readText())

    /** 取从 `marker` 起第一个大括号块的文本（含 marker）。 */
    private fun block(code: String, marker: String): String {
        val start = code.indexOf(marker)
        assertTrue("marker not found: $marker", start >= 0)
        var depth = 0
        var i = code.indexOf('{', start)
        require(i >= 0) { "no brace after $marker" }
        while (i < code.length) {
            when (code[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return code.substring(start, i + 1)
                }
            }
            i++
        }
        error("unbalanced braces after $marker")
    }

    private fun withoutComments(text: String): String =
        text.replace(Regex("/\\*.*?\\*/", RegexOption.DOT_MATCHES_ALL), "")
            .replace(Regex("//.*"), "")
}
