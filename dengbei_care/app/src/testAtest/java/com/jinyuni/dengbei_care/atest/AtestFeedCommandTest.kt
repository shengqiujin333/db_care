package com.jinyuni.dengbei_care.atest

import com.jinyuni.dengbei_care.BuildConfig
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-4（APP-CI）实现侧自检：`atest` 受控读数入口的参数校验矩阵与接线边界。
 *
 * 该测试只在 `testAtest` 源集编译（`:app:testAtestUnitTest`），与 `atest` 同一 BuildConfig。
 * 它证明：默认关闭、非法输入逐项拒绝、时间窗/非递减语义、dev_id 规范化、以及合法读数复用
 * 生产处理链并跳过云上传。不证明 BLE/433/网关/传感器或真机行为。
 */
class AtestFeedCommandTest {

    private val boundIds = setOf("6A002C00", "A1B2C3D4")
    private val now = 1_796_000_000L

    private fun input(
        devId: String? = "6A002C00",
        t: Int? = 217,
        h: Int? = 352,
        time: Long? = null,
        seq: String? = "t1"
    ) = AtestFeedCommand.Input(devId, t, h, time, seq)

    private fun validate(
        input: AtestFeedCommand.Input = input(),
        enabled: Boolean = true,
        serviceRunning: Boolean = true,
        lastInjected: Long? = null
    ) = AtestFeedCommand.validate(
        input = input,
        feedEnabled = enabled,
        serviceRunning = serviceRunning,
        boundDevIds = boundIds,
        nowSec = now,
        lastInjectedTimeSec = lastInjected
    )

    private fun rejectReason(result: AtestFeedCommand.Result): String {
        assertTrue("expected reject but was $result", result is AtestFeedCommand.Result.Reject)
        return (result as AtestFeedCommand.Result.Reject).reason
    }

    private fun accept(result: AtestFeedCommand.Result): AtestFeedCommand.Reading {
        assertTrue("expected accept but was $result", result is AtestFeedCommand.Result.Accept)
        return (result as AtestFeedCommand.Result.Accept).reading
    }

    // ---------- 构建标记与源集隔离 ----------

    @Test
    fun atestBuildEnablesIngestFlag() {
        assertTrue("atest 构建必须是 ATEST_INGEST=true", BuildConfig.ATEST_INGEST)
    }

    @Test
    fun receiverReusesProductionEntryAndSkipsUploadOnly() {
        val receiver = withoutComments(sourceAtest("TestFeedReceiver.kt"))
        assertTrue(receiver.contains("processTemperatureHumidityData"))
        assertTrue("注入必须传 skipCloudUpload = true", receiver.contains("skipCloudUpload = true"))
        assertFalse("测试入口不得直接写库", receiver.contains("storeAlarmEvent") || receiver.contains("storeTemperatureReading"))
        assertFalse("测试入口不得自行调 AlarmEvaluator", receiver.contains("AlarmEvaluator"))
        assertFalse("测试入口不得伪造 BLE 连接", receiver.contains("BluetoothGatt"))
    }

    @Test
    fun mainSourceHasNoAtestReferences() {
        val mainDir = File("src/main/java/com/jinyuni/dengbei_care")
            .takeIf { it.isDirectory }
            ?: File("app/src/main/java/com/jinyuni/dengbei_care")
        val offenders = mainDir.walkTopDown()
            .filter { it.isFile && it.extension == "kt" }
            .filter { file ->
                val text = withoutComments(file.readText())
                text.contains("com.jinyuni.dengbei_care.atest") ||
                        text.contains("TestFeedReceiver") ||
                        text.contains("AtestFeedCommand")
            }
            .map { it.path }
            .toList()
        assertEquals("main 源集不得引用 atest 测试入口: $offenders", emptyList<String>(), offenders)
    }

    @Test
    fun mainEntryPointKeepsDefaultSkipCloudUploadFalse() {
        val service = withoutComments(sourceMain("MqtttService.kt"))
        assertTrue(
            "生产入口必须保留默认 false",
            service.contains("skipCloudUpload: Boolean = false")
        )
        assertTrue("上传入队必须受该参数门控", service.contains("!skipCloudUpload"))
    }

    @Test
    fun allProductionCallSitesUseDefaultSkipCloudUpload() {
        val mainDir = File("src/main/java/com/jinyuni/dengbei_care")
            .takeIf { it.isDirectory }
            ?: File("app/src/main/java/com/jinyuni/dengbei_care")
        val calls = mainDir.walkTopDown()
            .filter { it.isFile && it.extension == "kt" }
            .flatMap { file ->
                callArguments(withoutComments(file.readText()), "processTemperatureHumidityData")
            }
            .toList()
        assertEquals("生产源集应只有 BLE / MQTT 两个调用点：$calls", 2, calls.size)
        calls.forEach { args ->
            assertFalse("生产调用点不得传 skipCloudUpload: $args", args.contains("skipCloudUpload"))
        }
    }

    // ---------- 启用 / 服务 ----------

    @Test
    fun rejectsWhenNotEnabled() {
        assertEquals(
            AtestFeedCommand.Reason.NOT_ENABLED,
            rejectReason(validate(enabled = false))
        )
    }

    @Test
    fun rejectsWhenServiceNotRunning() {
        assertEquals(
            AtestFeedCommand.Reason.SERVICE_NOT_RUNNING,
            rejectReason(validate(serviceRunning = false))
        )
    }

    @Test
    fun notEnabledTakesPrecedenceOverServiceState() {
        assertEquals(
            AtestFeedCommand.Reason.NOT_ENABLED,
            rejectReason(validate(enabled = false, serviceRunning = false))
        )
    }

    // ---------- dev_id ----------

    @Test
    fun rejectsMissingOrMalformedDevId() {
        listOf(null, "", "6A002C0", "6A002C000", "6A002C0G", "6A 02C00").forEach { devId ->
            assertEquals(
                "devId=$devId",
                AtestFeedCommand.Reason.BAD_DEV_ID,
                rejectReason(validate(input = input(devId = devId)))
            )
        }
    }

    @Test
    fun rejectsUnboundDevId() {
        assertEquals(
            AtestFeedCommand.Reason.UNBOUND,
            rejectReason(validate(input = input(devId = "DEADBEEF")))
        )
    }

    @Test
    fun normalizesLowercaseDevId() {
        val reading = accept(validate(input = input(devId = " 6a002c00 ")))
        assertEquals("6A002C00", reading.devId)
    }

    // ---------- 温度 / 湿度 ----------

    @Test
    fun rejectsMissingValues() {
        assertEquals(
            AtestFeedCommand.Reason.MISSING_T,
            rejectReason(validate(input = input(t = null)))
        )
        assertEquals(
            AtestFeedCommand.Reason.MISSING_H,
            rejectReason(validate(input = input(h = null)))
        )
    }

    @Test
    fun temperatureRangeBoundaries() {
        assertEquals(AtestFeedCommand.Reason.T_OUT_OF_RANGE, rejectReason(validate(input = input(t = -401))))
        assertEquals(-40.0, accept(validate(input = input(t = -400))).temperature, 0.0001)
        assertEquals(100.0, accept(validate(input = input(t = 1000))).temperature, 0.0001)
        assertEquals(AtestFeedCommand.Reason.T_OUT_OF_RANGE, rejectReason(validate(input = input(t = 1001))))
    }

    @Test
    fun humidityRangeBoundaries() {
        assertEquals(AtestFeedCommand.Reason.H_OUT_OF_RANGE, rejectReason(validate(input = input(h = -1))))
        assertEquals(0.0, accept(validate(input = input(h = 0))).humidity, 0.0001)
        assertEquals(100.0, accept(validate(input = input(h = 1000))).humidity, 0.0001)
        assertEquals(AtestFeedCommand.Reason.H_OUT_OF_RANGE, rejectReason(validate(input = input(h = 1001))))
    }

    @Test
    fun quantizesTenthsExactly() {
        assertEquals(21.7, accept(validate(input = input(t = 217))).temperature, 0.0001)
        assertEquals(35.2, accept(validate(input = input(h = 352))).humidity, 0.0001)
        assertEquals(0.1, accept(validate(input = input(t = 1))).temperature, 0.0001)
        assertEquals(-0.5, accept(validate(input = input(t = -5))).temperature, 0.0001)
        // 0.1 精度下不产生浮点漂移：21.7 → 217
        assertEquals(217, (accept(validate(input = input(t = 217))).temperature * 10).toInt())
    }

    // ---------- 时间窗 / 非递减 ----------

    @Test
    fun timeDefaultsToNow() {
        assertEquals(now, accept(validate(input = input(time = null))).timeSec)
    }

    @Test
    fun timeWindowBoundaries() {
        val oldest = now - AtestFeedCommand.TIME_WINDOW_SEC
        assertEquals(oldest, accept(validate(input = input(time = oldest))).timeSec)
        assertEquals(now, accept(validate(input = input(time = now))).timeSec)
        assertEquals(
            AtestFeedCommand.Reason.TIME_OUT_OF_WINDOW,
            rejectReason(validate(input = input(time = oldest - 1)))
        )
        assertEquals(
            AtestFeedCommand.Reason.TIME_OUT_OF_WINDOW,
            rejectReason(validate(input = input(time = now + 1)))
        )
    }

    @Test
    fun sameSecondReplayIsLegalButDecreasingIsRejected() {
        val t = now - 10
        assertEquals(t, accept(validate(input = input(time = t), lastInjected = t)).timeSec)
        assertEquals(
            t + 5,
            accept(validate(input = input(time = t + 5), lastInjected = t)).timeSec
        )
        assertEquals(
            AtestFeedCommand.Reason.TIME_DECREASING,
            rejectReason(validate(input = input(time = t - 1), lastInjected = t))
        )
    }

    // ---------- seq ----------

    @Test
    fun seqIsOptionalAndOnlyForCorrelation() {
        val withoutSeq = accept(validate(input = input(seq = null)))
        assertEquals("-", withoutSeq.seqForLog)
        assertNull(withoutSeq.seq)
        val withSeq = accept(validate(input = input(seq = "grd-02-a")))
        assertEquals("grd-02-a", withSeq.seqForLog)
    }

    @Test
    fun longSeqIsTruncatedForLogOnly() {
        val seq = "x".repeat(200)
        assertEquals(64, accept(validate(input = input(seq = seq))).seqForLog.length)
    }

    // ---------- SW-GRD-02 关心的时间线：守护关闭期新值 → 重启守护 ----------

    @Test
    fun guardOffNewValueAndPostRestartInjectionAreBothAccepted() {
        // 守护关闭期间注入新值 y≠x：入口只负责把读数交给生产链，守护门控由 MqtttService 判定
        val whileGuardOff = accept(
            validate(input = input(t = 195, h = 400, time = now - 900), lastInjected = null)
        )
        assertEquals(19.5, whileGuardOff.temperature, 0.0001)

        // 重启守护后再注入同一新值：重新 ENABLE 后 lastInjected 复位并不受时间递减影响
        val afterRestart = accept(
            validate(input = input(t = 195, h = 400, time = now - 300), lastInjected = null)
        )
        assertEquals(whileGuardOff.devId, afterRestart.devId)
        assertEquals(afterRestart.tX10, whileGuardOff.tX10)
    }

    // ---------- helpers ----------

    private fun sourceAtest(relative: String): String {
        val candidates = listOf(
            File("src/atest/java/com/jinyuni/dengbei_care/atest/$relative"),
            File("app/src/atest/java/com/jinyuni/dengbei_care/atest/$relative")
        )
        val file = candidates.firstOrNull { it.isFile }
            ?: error("atest source not found: $relative (cwd=${File(".").absolutePath})")
        return file.readText()
    }

    private fun sourceMain(relative: String): String {
        val candidates = listOf(
            File("src/main/java/com/jinyuni/dengbei_care/$relative"),
            File("app/src/main/java/com/jinyuni/dengbei_care/$relative")
        )
        val file = candidates.firstOrNull { it.isFile }
            ?: error("main source not found: $relative (cwd=${File(".").absolutePath})")
        return file.readText()
    }

    private fun withoutComments(text: String): String =
        text.replace(Regex("/\\*.*?\\*/", RegexOption.DOT_MATCHES_ALL), "")
            .replace(Regex("//.*"), "")

    /** 提取 `function(...)` 的实参文本（跳过 `fun function(` 声明），用于调用点静态核查。 */
    private fun callArguments(code: String, function: String): List<String> {
        val result = mutableListOf<String>()
        val marker = "$function("
        var index = code.indexOf(marker)
        while (index >= 0) {
            val declaration = code.substring(maxOf(0, index - 8), index).contains("fun")
            val open = code.indexOf('(', index)
            var depth = 0
            var i = open
            var close = -1
            while (i < code.length) {
                when (code[i]) {
                    '(' -> depth++
                    ')' -> {
                        depth--
                        if (depth == 0) {
                            close = i
                            break
                        }
                    }
                }
                i++
            }
            if (!declaration && close > open) result.add(code.substring(open + 1, close))
            index = code.indexOf(marker, index + marker.length)
        }
        return result
    }
}
