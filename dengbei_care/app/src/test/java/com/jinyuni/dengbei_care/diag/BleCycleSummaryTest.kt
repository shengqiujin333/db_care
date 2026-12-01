package com.jinyuni.dengbei_care.diag

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-3（D6-a）BLE 读取周期汇总的宿主机验证。
 *
 * 覆盖：attempts 计数、终态“最后一次生效”、耗时非负、mtu/valueSize/devCount 仅本周期有值、
 * `na` 兜底与稳定单行格式。汇总只是观测，不涉及重试/超时/门控参数。
 */
class BleCycleSummaryTest {

    @Test
    fun lineFormatIsStableAndParseable() {
        val line = BleCycleSummary.line(
            BleCycleSummary.Summary(
                attempts = 3,
                finalState = "DATA_OK",
                elapsedMs = 12_345,
                mtu = 240,
                valueSize = 160,
                devCount = 1
            )
        )
        assertEquals(
            "BleCycleSummary attempts=3 final=DATA_OK elapsedMs=12345 mtu=240 valueSize=160 devCount=1",
            line
        )
        val fields = line.split(" ").filter { it.contains("=") }
            .associate { it.substringBefore("=") to it.substringAfter("=") }
        assertEquals("3", fields["attempts"])
        assertEquals("DATA_OK", fields["final"])
        assertEquals("12345", fields["elapsedMs"])
        assertEquals("240", fields["mtu"])
        assertEquals("160", fields["valueSize"])
        assertEquals("1", fields["devCount"])
    }

    @Test
    fun unavailableFieldsUseNa() {
        val line = BleCycleSummary.line(
            BleCycleSummary.Summary(
                attempts = 0,
                finalState = "GATEWAY_UNSET",
                elapsedMs = 0,
                mtu = null,
                valueSize = null,
                devCount = null
            )
        )
        assertTrue(line.contains("mtu=na valueSize=na devCount=na"))
        assertEquals("BleCycleSummary", BleCycleSummary.TAG)
    }

    @Test
    fun trackerCountsAttemptsAndKeepsLastNonBlankState() {
        val tracker = BleCycleTracker(startMs = 1_000)
        tracker.onAttempt()
        tracker.onLinkState("CONNECTING")
        tracker.onAttempt()
        tracker.onLinkState("READ_INCOMPLETE")
        tracker.onAttempt()
        tracker.onLinkState("CONNECT_FAILED")

        val summary = tracker.summary(nowMs = 4_500)
        assertEquals(3, summary.attempts)
        assertEquals("CONNECT_FAILED", summary.finalState)
        assertEquals(3_500L, summary.elapsedMs)
    }

    @Test
    fun trackerRecordsFrameMetadataOnlyWhenAvailable() {
        val tracker = BleCycleTracker(startMs = 0)
        assertNull(tracker.mtu)
        assertNull(tracker.valueSize)
        assertNull(tracker.devCount)

        tracker.onMtu(240)
        tracker.onValueSize(160)
        tracker.onDevCount(1)
        tracker.onLinkState("DATA_OK")

        val summary = tracker.summary(nowMs = 900)
        assertEquals(240, summary.mtu)
        assertEquals(160, summary.valueSize)
        assertEquals(1, summary.devCount)
        assertEquals("DATA_OK", summary.finalState)
    }

    @Test
    fun transientConnectingNeverBecomesFinalState() {
        // EV-SW-ALM-DIAG-20261202 §5 实测缺陷：读取成功的周期汇总成 final=CONNECTING。
        // 中间态不得成为终态；成功周期必须输出 DATA_OK。
        assertTrue(BleCycleSummary.TRANSIENT_STATES.contains("CONNECTING"))
        assertFalse(BleCycleSummary.isTerminalState("CONNECTING"))
        assertTrue(BleCycleSummary.isTerminalState("DATA_OK"))

        val tracker = BleCycleTracker(startMs = 0)
        tracker.onLinkState("CONNECTING")
        tracker.onMtu(240)
        tracker.onAttempt()
        tracker.onValueSize(160)
        tracker.onDevCount(1)
        assertNull("CONNECTING 不得被当作终态", tracker.finalState)

        tracker.onLinkState("DATA_OK")
        val summary = tracker.summary(nowMs = 100)
        assertEquals("DATA_OK", summary.finalState)
        assertEquals(240, summary.mtu)
        assertEquals(160, summary.valueSize)
        assertEquals(1, summary.devCount)
    }

    @Test
    fun lastTerminalStateWinsWithinCycle() {
        // 同一周期先成功后再失败：汇总取最后一次终态（与首页链路条终态一致）
        val tracker = BleCycleTracker(startMs = 0)
        tracker.onAttempt()
        tracker.onLinkState("DATA_OK")
        tracker.onAttempt()
        tracker.onLinkState("CONNECTING")
        tracker.onLinkState("READ_INCOMPLETE")
        assertEquals("READ_INCOMPLETE", tracker.summary(nowMs = 1).finalState)
    }

    @Test
    fun terminalStateWrittenOnAnotherThreadIsVisibleToSummary() {
        // BLE GATT 回调线程写入、读取协程汇总：@Volatile 字段必须在跨线程后可见
        val tracker = BleCycleTracker(startMs = 0)
        tracker.onLinkState("CONNECTING")
        val writer = Thread { tracker.onLinkState("DATA_OK") }
        writer.start()
        writer.join()
        assertEquals("DATA_OK", tracker.summary(nowMs = 2).finalState)
    }

    @Test
    fun blankStateIsIgnoredAndFallbackApplies() {
        val tracker = BleCycleTracker(startMs = 10)
        tracker.onLinkState("  ")
        val summary = tracker.summary(nowMs = 10)
        assertEquals(BleCycleSummary.FINAL_UNKNOWN, summary.finalState)
        assertEquals(0, summary.attempts)
        assertEquals(0L, summary.elapsedMs)
    }

    @Test
    fun elapsedIsNeverNegative() {
        val tracker = BleCycleTracker(startMs = 5_000)
        val summary = tracker.summary(nowMs = 1_000)
        assertEquals(0L, summary.elapsedMs)
    }

    @Test
    fun gatewayTerminalStatesArePassedThroughUnchanged() {
        // 既有 GatewayReadState 终态码必须原样出现在汇总里（不新增/不改名）
        listOf("DATA_OK", "GATEWAY_NO_DATA", "GATEWAY_NO_DEVICE", "READ_INCOMPLETE", "READ_INVALID")
            .forEach { state ->
                val tracker = BleCycleTracker(startMs = 0)
                tracker.onAttempt()
                tracker.onLinkState(state)
                assertEquals(state, tracker.summary(nowMs = 1).finalState)
            }
    }

    @Test
    fun emitNeverThrows() {
        BleCycleSummary.emit(
            BleCycleSummary.Summary(0, "GATEWAY_UNSET", 0, null, null, null)
        )
        assertFalse(BleCycleSummary.NA.isBlank())
    }
}
