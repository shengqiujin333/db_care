package com.jinyuni.dengbei_care.telemetry

import java.util.concurrent.atomic.AtomicInteger
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-2（D2 / D-44..D-47）普通报警 episode 去重宿主机矩阵测试。
 *
 * 覆盖：同值/变值/类型变化/正常清除/守护关闭/floor 899999-900000-900001/持久化往返/
 * 损坏串/24 h 过期/量化负数与 0.1/非有限值/连续读取顺序。
 * 紧急 >65 ℃ 不进入本模块（由 MqtttService 独立路径保持现状），此处只验证“误传时不产生
 * 普通副作用、不消费普通 episode”。
 */
class AlarmEpisodeTrackerTest {

    private val base = 1_700_000_000_000L
    private val floor = AlarmEpisodeTracker.SIDE_EFFECT_FLOOR_MS

    private fun state(
        key: String? = null,
        alarmed: Boolean = false,
        lastSideEffectAt: Long = 0L,
        updatedAt: Long = base
    ) = AlarmEpisodeTracker.State(key, alarmed, lastSideEffectAt, updatedAt)

    private fun threshold(
        t10: Int? = 234,
        h10: Int? = 358,
        now: Long = base,
        guardOn: Boolean = true,
        state: AlarmEpisodeTracker.State? = null
    ) = AlarmEpisodeTracker.onEvaluation(
        state = state,
        outcome = AlarmEvaluator.Outcome.THRESHOLD,
        temperatureX10 = t10,
        humidityX10 = h10,
        nowMs = now,
        guardOn = guardOn
    )

    private fun drop(
        t10: Int? = 234,
        h10: Int? = 358,
        now: Long = base,
        guardOn: Boolean = true,
        state: AlarmEpisodeTracker.State? = null
    ) = AlarmEpisodeTracker.onEvaluation(
        state = state,
        outcome = AlarmEvaluator.Outcome.DROP,
        temperatureX10 = t10,
        humidityX10 = h10,
        nowMs = now,
        guardOn = guardOn
    )

    private fun none(now: Long = base, state: AlarmEpisodeTracker.State? = null) =
        AlarmEpisodeTracker.onEvaluation(
            state = state,
            outcome = AlarmEvaluator.Outcome.NONE,
            temperatureX10 = null,
            humidityX10 = null,
            nowMs = now,
            guardOn = true
        )

    // ---------- 量化 ----------

    @Test
    fun quantize_supportsTenthsNegativeAndZero() {
        assertEquals(234, AlarmEpisodeTracker.quantizeX10(23.4))
        assertEquals(358, AlarmEpisodeTracker.quantizeX10(35.8))
        assertEquals(1, AlarmEpisodeTracker.quantizeX10(0.1))
        assertEquals(0, AlarmEpisodeTracker.quantizeX10(0.0))
        assertEquals(-1, AlarmEpisodeTracker.quantizeX10(-0.1))
        assertEquals(-123, AlarmEpisodeTracker.quantizeX10(-12.3))
        assertEquals(-400, AlarmEpisodeTracker.quantizeX10(-40.0))
    }

    @Test
    fun quantize_nonFiniteOrOutOfRange_isNull() {
        assertNull(AlarmEpisodeTracker.quantizeX10(Double.NaN))
        assertNull(AlarmEpisodeTracker.quantizeX10(Double.POSITIVE_INFINITY))
        assertNull(AlarmEpisodeTracker.quantizeX10(Double.NEGATIVE_INFINITY))
        assertNull(AlarmEpisodeTracker.quantizeX10(1e30))
        assertNull(AlarmEpisodeTracker.quantizeX10(-1e30))
    }

    // ---------- 清除 ----------

    @Test
    fun none_clearsEpisodeAndKeepsLastSideEffectAt() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base - 10)
        val decision = none(now = base + 60_000, state = prior)

        assertFalse(decision.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.NO_ALARM, decision.reason)
        assertNull(decision.nextState.episodeKey)
        assertFalse(decision.nextState.episodeAlarmed)
        assertEquals(base - 10, decision.nextState.lastSideEffectAt)
        assertEquals(base + 60_000, decision.nextState.updatedAt)
    }

    @Test
    fun notConfigured_clearsEpisode() {
        val prior = state("DROP|234|358", alarmed = true, lastSideEffectAt = base)
        val decision = AlarmEpisodeTracker.onEvaluation(
            state = prior,
            outcome = AlarmEvaluator.Outcome.NOT_CONFIGURED,
            temperatureX10 = 234,
            humidityX10 = 358,
            nowMs = base + 1_000,
            guardOn = true
        )

        assertFalse(decision.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.NO_ALARM, decision.reason)
        assertNull(decision.nextState.episodeKey)
        assertEquals(base, decision.nextState.lastSideEffectAt)
    }

    @Test
    fun nonFiniteQuantizedValue_treatedAsNoAlarmAndClearsEpisode() {
        val prior = state("THRESHOLD|234|358", alarmed = false, lastSideEffectAt = 0L)
        val decision = threshold(t10 = null, h10 = 358, state = prior)

        assertFalse(decision.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.NO_ALARM, decision.reason)
        assertNull(decision.nextState.episodeKey)
    }

    // ---------- 新 episode / key 形状 ----------

    @Test
    fun firstThreshold_buildsKeyAndFires() {
        val decision = threshold()

        assertTrue(decision.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.FIRE, decision.reason)
        assertEquals("THRESHOLD|234|358", decision.nextState.episodeKey)
        assertFalse(decision.nextState.episodeAlarmed)
        assertEquals(base, decision.nextState.updatedAt)
    }

    @Test
    fun typeChange_makesNewEpisode() {
        val dropState = drop().nextState // DROP|234|358, 未消费
        val decision = threshold(state = dropState)

        assertTrue(decision.fireSideEffect)
        assertEquals("THRESHOLD|234|358", decision.nextState.episodeKey)
    }

    @Test
    fun negativeQuantizedValues_areEncodedInKey() {
        val decision = drop(t10 = -123, h10 = 358)

        assertTrue(decision.fireSideEffect)
        assertEquals("DROP|-123|358", decision.nextState.episodeKey)
    }

    // ---------- 同一 key：只副作用一次 ----------

    @Test
    fun sameKey_afterSideEffect_neverFiresAgainAcrossCyclesAnd900s() {
        var s = threshold(t10 = 234).nextState
        s = AlarmEpisodeTracker.onSideEffectFired(s, base)

        // 180 s 间隔连续 6 个周期（覆盖 ≥900 s）
        for (cycle in 1..6) {
            val now = base + cycle * 180_000L
            val d = threshold(t10 = 234, now = now, state = s)
            assertFalse("cycle=$cycle 不得重复触发", d.fireSideEffect)
            assertEquals(AlarmEpisodeTracker.Reason.EPISODE_ALREADY_ALARMED, d.reason)
            s = d.nextState
        }

        val after900 = threshold(t10 = 234, now = base + floor, state = s)
        assertFalse(after900.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.EPISODE_ALREADY_ALARMED, after900.reason)
    }

    @Test
    fun sameKey_slightlyChangedByOneTenth_isNewEpisode() {
        var s = threshold(t10 = 234, h10 = 358).nextState
        s = AlarmEpisodeTracker.onSideEffectFired(s, base)

        val d = threshold(t10 = 235, h10 = 358, now = base + floor, state = s)
        assertTrue(d.fireSideEffect)
        assertEquals("THRESHOLD|235|358", d.nextState.episodeKey)
    }

    @Test
    fun humidityChange_isNewEpisode() {
        var s = threshold(t10 = 234, h10 = 358).nextState
        s = AlarmEpisodeTracker.onSideEffectFired(s, base)

        val d = threshold(t10 = 234, h10 = 357, now = base + floor, state = s)
        assertTrue(d.fireSideEffect)
        assertEquals("THRESHOLD|234|357", d.nextState.episodeKey)
    }

    // ---------- floor 边界 ----------

    @Test
    fun floor_899999ms_blocksNewEpisode() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base)
        val d = threshold(t10 = 250, now = base + 899_999, state = prior)

        assertFalse(d.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.FLOOR_NOT_ELAPSED, d.reason)
        assertEquals("THRESHOLD|250|358", d.nextState.episodeKey)
        assertFalse(d.nextState.episodeAlarmed)
        assertEquals(base, d.nextState.lastSideEffectAt)
    }

    @Test
    fun floor_900000ms_firesOnce() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base)
        val d = threshold(t10 = 250, now = base + 900_000, state = prior)

        assertTrue(d.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.FIRE, d.reason)
    }

    @Test
    fun floor_900001ms_firesOnce() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base)
        val d = threshold(t10 = 250, now = base + 900_001, state = prior)

        assertTrue(d.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.FIRE, d.reason)
    }

    @Test
    fun newEpisode_insideFloor_firesAfterFloorOnSameKeyRead() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base)

        // 值变化后 floor 内：只记录新 key，不消费
        val blocked = threshold(t10 = 250, now = base + 120_000, state = prior)
        assertFalse(blocked.fireSideEffect)
        assertFalse(blocked.nextState.episodeAlarmed)

        // floor 后第一次同 key 读取：触发一次
        val fired = threshold(t10 = 250, now = base + floor, state = blocked.nextState)
        assertTrue(fired.fireSideEffect)

        // 消费后同 key 不再触发
        val consumed = AlarmEpisodeTracker.onSideEffectFired(fired.nextState, base + floor)
        val again = threshold(t10 = 250, now = base + 2 * floor, state = consumed)
        assertFalse(again.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.EPISODE_ALREADY_ALARMED, again.reason)
    }

    // ---------- 守护关闭 ----------

    @Test
    fun guardOff_recordsKeyWithoutFiringOrConsuming() {
        val d = threshold(now = base, guardOn = false)

        assertFalse(d.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.GUARD_OFF, d.reason)
        assertEquals("THRESHOLD|234|358", d.nextState.episodeKey)
        assertFalse(d.nextState.episodeAlarmed)
        assertEquals(0L, d.nextState.lastSideEffectAt)
    }

    @Test
    fun guardOff_thenGuardOn_sameValueCanAlarmOnce() {
        val off = threshold(now = base, guardOn = false)
        val on = threshold(now = base + 180_000, guardOn = true, state = off.nextState)

        assertTrue(on.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.FIRE, on.reason)

        val consumed = AlarmEpisodeTracker.onSideEffectFired(on.nextState, base + 180_000)
        val after = threshold(now = base + floor, guardOn = true, state = consumed)
        assertFalse(after.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.EPISODE_ALREADY_ALARMED, after.reason)
    }

    @Test
    fun guardOff_newValueAfterOldAlarm_recordsNewKeyAndFiresOnRestart() {
        var s = threshold(t10 = 234).nextState
        s = AlarmEpisodeTracker.onSideEffectFired(s, base)

        // 守护关闭期间出现 y≠x：只更新状态
        val off = threshold(t10 = 250, now = base + 200_000, guardOn = false, state = s)
        assertFalse(off.fireSideEffect)
        assertEquals("THRESHOLD|250|358", off.nextState.episodeKey)
        assertFalse(off.nextState.episodeAlarmed)
        assertEquals(base, off.nextState.lastSideEffectAt)

        // 重新启动守护（服务已 clearEpisodes）后当前值可报警一次；距上次副作用须满 900 s floor
        val cleared = AlarmEpisodeTracker.cleared(off.nextState, base + 210_000)
        val on = threshold(t10 = 250, now = base + floor, guardOn = true, state = cleared)
        assertTrue(on.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.FIRE, on.reason)
        assertEquals(base, on.nextState.lastSideEffectAt)
    }

    @Test
    fun guardOff_doesNotConsumeExistingUnarmedEpisode() {
        val recorded = threshold(now = base, guardOn = false)
        val on = threshold(now = base + 1_000, guardOn = true, state = recorded.nextState)
        assertTrue(on.fireSideEffect)
    }

    // ---------- 显式守护会话边界 ----------

    @Test
    fun cleared_resetsKeyAndConsumption_keepsLastSideEffectAt() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base, updatedAt = base)
        val cleared = AlarmEpisodeTracker.cleared(prior, base + 60_000)

        assertNull(cleared.episodeKey)
        assertFalse(cleared.episodeAlarmed)
        assertEquals(base, cleared.lastSideEffectAt)
        assertEquals(base + 60_000, cleared.updatedAt)
    }

    @Test
    fun cleared_thenGuardOn_firesAfterFloor_andNotBefore() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base)
        val cleared = AlarmEpisodeTracker.cleared(prior, base + 60_000)

        val insideFloor = threshold(t10 = 234, now = base + floor - 1, state = cleared)
        assertFalse(insideFloor.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.FLOOR_NOT_ELAPSED, insideFloor.reason)

        val atFloor = threshold(t10 = 234, now = base + floor, state = cleared)
        assertTrue(atFloor.fireSideEffect)
    }

    @Test
    fun cleared_sameValueFiresOnlyOnceAfterRestart() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base)
        val cleared = AlarmEpisodeTracker.cleared(prior, base + floor)
        val fired = threshold(now = base + floor, state = cleared)
        assertTrue(fired.fireSideEffect)

        val consumed = AlarmEpisodeTracker.onSideEffectFired(fired.nextState, base + floor)
        val next = threshold(now = base + 2 * floor, state = consumed)
        assertFalse(next.fireSideEffect)
    }

    // ---------- 24 h 过期 ----------

    @Test
    fun expiredState_isTreatedAsEmptyAndAllowsOneAlarm() {
        val expired = state(
            "THRESHOLD|234|358",
            alarmed = true,
            lastSideEffectAt = base - 1_000,
            updatedAt = base - AlarmEpisodeTracker.MAX_EPISODE_AGE_MS - 1
        )
        val d = threshold(now = base, state = expired)

        assertTrue(d.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.FIRE, d.reason)
        // 过期状态整体丢弃，lastSideEffectAt 从空状态开始
        assertEquals(0L, d.nextState.lastSideEffectAt)
    }

    @Test
    fun expiryBoundary_exactly24h_isNotExpired() {
        val boundary = state(
            "THRESHOLD|234|358",
            alarmed = true,
            lastSideEffectAt = base - 1_000,
            updatedAt = base - AlarmEpisodeTracker.MAX_EPISODE_AGE_MS
        )
        assertFalse(AlarmEpisodeTracker.isExpired(boundary, base))
        val d = threshold(now = base, state = boundary)
        assertFalse(d.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.EPISODE_ALREADY_ALARMED, d.reason)
    }

    @Test
    fun clockBackwards_isNotExpired() {
        val s = state("THRESHOLD|234|358", alarmed = true, updatedAt = base + 60_000)
        assertFalse(AlarmEpisodeTracker.isExpired(s, base))
    }

    // ---------- 编解码 ----------

    @Test
    fun encodeDecode_roundTripAlarmedState() {
        val s = state("THRESHOLD|-12|358", alarmed = true, lastSideEffectAt = 123_456L, updatedAt = 789_012L)
        val decoded = AlarmEpisodeTracker.decode(AlarmEpisodeTracker.encode(s))

        assertEquals(s, decoded)
    }

    @Test
    fun encodeDecode_roundTripEmptyKey() {
        val s = state(null, alarmed = false, lastSideEffectAt = 999L, updatedAt = 1_000L)
        assertEquals(s, AlarmEpisodeTracker.decode(AlarmEpisodeTracker.encode(s)))
    }

    @Test
    fun decode_corruptedStrings_returnNull() {
        val corrupted = listOf(
            null,
            "",
            "   ",
            "garbage",
            "v1",
            "v1||0|1",
            "v2|THRESHOLD|234|358|0|1|2",
            "v1|THRESHOLD|234|358|2|1|2",
            "v1|THRESHOLD|234|358|0|-1|2",
            "v1|THRESHOLD|234|358|0|1|-2",
            "v1|THRESHOLD|abc|358|0|1|2",
            "v1|THRESHOLD|234|358|0|notANumber|2",
            "v1|THRESHOLD|234|358|0|1|notANumber",
            "v1|NONE|234|358|0|1|2"
        )
        corrupted.forEach { raw ->
            assertNull("应拒绝损坏串: $raw", AlarmEpisodeTracker.decode(raw))
        }
    }

    @Test
    fun decode_alarmedWithoutKey_isRejected() {
        assertNull(AlarmEpisodeTracker.decode("v1||1|10|20"))
        // 无 key 且未消费是合法的空状态
        assertEquals(
            state(null, alarmed = false, lastSideEffectAt = 10L, updatedAt = 20L),
            AlarmEpisodeTracker.decode("v1||0|10|20")
        )
    }

    @Test
    fun decode_keyWithExtraPipes_isRejected() {
        assertNull(AlarmEpisodeTracker.decode("v1|THRESHOLD|234|358|extra|0|1|2"))
    }

    // ---------- 紧急误传 / 顺序 ----------

    @Test
    fun emergencyPassedByMistake_doesNotProduceOrdinarySideEffectOrMutateEpisode() {
        val prior = state("THRESHOLD|234|358", alarmed = true, lastSideEffectAt = base)
        val d = AlarmEpisodeTracker.onEvaluation(
            state = prior,
            outcome = AlarmEvaluator.Outcome.EMERGENCY,
            temperatureX10 = 700,
            humidityX10 = 358,
            nowMs = base + 10_000,
            guardOn = true
        )

        assertFalse(d.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.NO_ALARM, d.reason)
        assertEquals("THRESHOLD|234|358", d.nextState.episodeKey)
        assertTrue(d.nextState.episodeAlarmed)
        assertEquals(base, d.nextState.lastSideEffectAt)
    }

    @Test
    fun concurrentOrdering_secondEvaluationAfterFireIsSuppressed() {
        // 模拟 BLE/MQTT 两个来源对同一 key 的顺序判定：第一个消费后第二个必须被抑制
        val first = threshold(now = base)
        assertTrue(first.fireSideEffect)
        val consumed = AlarmEpisodeTracker.onSideEffectFired(first.nextState, base)

        val second = threshold(now = base + 1_000, state = consumed)
        assertFalse(second.fireSideEffect)
        assertEquals(AlarmEpisodeTracker.Reason.EPISODE_ALREADY_ALARMED, second.reason)
    }

    @Test
    fun concurrentThreadsWithCallerLock_produceExactlyOneSideEffect() {
        // 与服务端调用模式一致：调用方用同一把锁包住“判定→副作用→写状态”。
        val lock = Any()
        var shared: AlarmEpisodeTracker.State? = null
        val fires = AtomicInteger(0)
        val workers = (1..8).map {
            Thread {
                repeat(50) {
                    synchronized(lock) {
                        val d = threshold(now = base, state = shared)
                        if (d.fireSideEffect) {
                            fires.incrementAndGet()
                            shared = AlarmEpisodeTracker.onSideEffectFired(d.nextState, base)
                        } else {
                            shared = d.nextState
                        }
                    }
                }
            }
        }
        workers.forEach { it.start() }
        workers.forEach { it.join(5_000) }

        assertEquals("同一 episode 只允许一次副作用", 1, fires.get())
        assertEquals(true, shared?.episodeAlarmed)
    }

    @Test
    fun repeatedEvaluation_refreshesUpdatedAt_soActiveEpisodeDoesNotExpire() {
        var s = threshold(now = base).nextState
        s = AlarmEpisodeTracker.onSideEffectFired(s, base)
        val later = base + 20L * 60L * 60L * 1000L // 20 h 后仍在守护
        val d = threshold(now = later, state = s)

        assertFalse(d.fireSideEffect)
        assertEquals(later, d.nextState.updatedAt)
        assertFalse(AlarmEpisodeTracker.isExpired(d.nextState, later + AlarmEpisodeTracker.MAX_EPISODE_AGE_MS))
    }

    @Test
    fun constants_matchDesign() {
        assertEquals(900_000L, AlarmEpisodeTracker.SIDE_EFFECT_FLOOR_MS)
        assertEquals(24L * 60L * 60L * 1000L, AlarmEpisodeTracker.MAX_EPISODE_AGE_MS)
        assertEquals(9, AlarmEpisodeTracker.MAX_TRACKED_DEVICES)
    }
}
