package com.jinyuni.dengbei_care.telemetry

import kotlin.math.roundToInt

/**
 * 普通报警的 episode 去重纯逻辑（AA-007 A-2 / D-44 / D-45 / D-46）。
 *
 * 语义：同一设备、同一报警类型、同一量化读数（温度 ×10、湿度 ×10）构成一个普通报警
 * episode；**同一 episode 只产生一次普通副作用**。`SIDE_EFFECT_FLOOR_MS` 只是新 episode
 * 的最小副作用间隔（floor），不再承担“同一值每 900 s 复报”的职责。
 *
 * 保持现状：紧急报警（>65.0℃）**不进入本模块**，仍由调用方每次读取/判定触发，且不更新
 * 普通 `lastSideEffectAt`。
 *
 * 本文件不引用任何 Android 类型，可在宿主机 JVM 单测中直接覆盖全部判定分支。
 */
object AlarmEpisodeTracker {

    /** 新 episode 的最小副作用间隔（900 s）；只限制新 episode，不对同一 key 定时复报 */
    const val SIDE_EFFECT_FLOOR_MS: Long = 900_000L

    /** episode 状态的最长保留时间（24 h）；超过后按空状态处理，避免长期停机无限抑制 */
    const val MAX_EPISODE_AGE_MS: Long = 24L * 60L * 60L * 1000L

    /** 最多保留的每设备状态条数（与网关完整传输的设备上限一致，保证键数量有界） */
    const val MAX_TRACKED_DEVICES: Int = 9

    /** 判定原因（用于诊断日志；不改变业务分支） */
    enum class Reason {
        /** 无报警 / 未配置 / 读数非有限值：不产生副作用 */
        NO_ALARM,

        /** 守护关闭：只记录 episode key，不消耗副作用资格 */
        GUARD_OFF,

        /** 本 episode 已经产生过副作用 */
        EPISODE_ALREADY_ALARMED,

        /** 距上次普通副作用不足 900 s（floor 未到） */
        FLOOR_NOT_ELAPSED,

        /** 允许产生副作用 */
        FIRE
    }

    /**
     * 单设备 episode 状态。
     *
     * @param episodeKey `"THRESHOLD|234|358"` / `"DROP|234|358"`；null 表示当前无报警 episode
     * @param episodeAlarmed 本 episode 是否已产生副作用
     * @param lastSideEffectAt 最近一次普通副作用时刻（epoch ms）；0 表示从未产生
     * @param updatedAt 状态最后更新时间（epoch ms），用于 24 h 过期判定
     */
    data class State(
        val episodeKey: String?,
        val episodeAlarmed: Boolean,
        val lastSideEffectAt: Long,
        val updatedAt: Long
    )

    data class Decision(
        val fireSideEffect: Boolean,
        val nextState: State,
        val reason: Reason
    )

    /** 非有限值（NaN/Inf）返回 null；其余按 ×10 四舍五入量化，支持负数与 0.1 */
    fun quantizeX10(value: Double): Int? {
        if (!value.isFinite()) return null
        val scaled = value * 10.0
        if (scaled > Int.MAX_VALUE.toDouble() || scaled < Int.MIN_VALUE.toDouble()) return null
        return scaled.roundToInt()
    }

    /** 状态是否已超过 24 h 保留期（时钟回拨导致的负数年龄不视为过期） */
    fun isExpired(state: State, nowMs: Long): Boolean =
        nowMs - state.updatedAt > MAX_EPISODE_AGE_MS

    /**
     * 一次普通报警判定。
     *
     * 调用方必须只传 [AlarmEvaluator.Outcome.DROP] / [AlarmEvaluator.Outcome.THRESHOLD] /
     * [AlarmEvaluator.Outcome.NONE] / [AlarmEvaluator.Outcome.NOT_CONFIGURED]；紧急报警由调用方
     * 独立处理。若误传 EMERGENCY，本函数按“不产生普通副作用”处理且保留既有 episode。
     */
    fun onEvaluation(
        state: State?,
        outcome: AlarmEvaluator.Outcome,
        temperatureX10: Int?,
        humidityX10: Int?,
        nowMs: Long,
        guardOn: Boolean
    ): Decision {
        val effective = state?.takeIf { !isExpired(it, nowMs) }

        if (outcome == AlarmEvaluator.Outcome.EMERGENCY) {
            // 防御性分支：紧急报警不走普通 episode 去重，也不消耗/清除普通状态。
            val next = effective?.copy(updatedAt = nowMs) ?: State(null, false, 0L, nowMs)
            return Decision(false, next, Reason.NO_ALARM)
        }

        if (outcome == AlarmEvaluator.Outcome.NONE || outcome == AlarmEvaluator.Outcome.NOT_CONFIGURED) {
            val next = State(
                episodeKey = null,
                episodeAlarmed = false,
                lastSideEffectAt = effective?.lastSideEffectAt ?: 0L,
                updatedAt = nowMs
            )
            return Decision(false, next, Reason.NO_ALARM)
        }

        // DROP / THRESHOLD：量化值缺失（非有限值/越界）按无报警处理，不伪造 key、不抑制后续报警。
        if (temperatureX10 == null || humidityX10 == null) {
            val next = State(
                episodeKey = null,
                episodeAlarmed = false,
                lastSideEffectAt = effective?.lastSideEffectAt ?: 0L,
                updatedAt = nowMs
            )
            return Decision(false, next, Reason.NO_ALARM)
        }

        val key = makeKey(outcome, temperatureX10, humidityX10)
        val isNewEpisode = effective?.episodeKey == null || key != effective.episodeKey
        val alreadyAlarmed = !isNewEpisode && effective?.episodeAlarmed == true
        val lastSideEffectAt = effective?.lastSideEffectAt ?: 0L

        val next = State(
            episodeKey = key,
            episodeAlarmed = alreadyAlarmed,
            lastSideEffectAt = lastSideEffectAt,
            updatedAt = nowMs
        )

        return when {
            !guardOn -> Decision(false, next, Reason.GUARD_OFF)
            alreadyAlarmed -> Decision(false, next, Reason.EPISODE_ALREADY_ALARMED)
            !floorElapsed(lastSideEffectAt, nowMs) -> Decision(false, next, Reason.FLOOR_NOT_ELAPSED)
            else -> Decision(true, next, Reason.FIRE)
        }
    }

    /** 副作用实际发出后调用：消费本 episode 并记录时间（episodeKey 为空时不消费） */
    fun onSideEffectFired(state: State, nowMs: Long): State {
        if (state.episodeKey == null) {
            return state.copy(episodeAlarmed = false, updatedAt = nowMs)
        }
        return state.copy(
            episodeAlarmed = true,
            lastSideEffectAt = nowMs,
            updatedAt = nowMs
        )
    }

    /**
     * 显式守护会话边界（服务收到 START_STOP_GUARD 1.0/0.0）：清除 episode key 与消费标记，
     * 但保留 [State.lastSideEffectAt]，floor 继续生效。
     */
    fun cleared(state: State, nowMs: Long): State = State(
        episodeKey = null,
        episodeAlarmed = false,
        lastSideEffectAt = state.lastSideEffectAt,
        updatedAt = nowMs
    )

    /** 序列化格式：`v1|<key>|alarmed|lastSideEffectAt|updatedAt`（key 可含 `|`） */
    fun encode(state: State): String {
        val key = state.episodeKey ?: ""
        return "v1|$key|${if (state.episodeAlarmed) 1 else 0}|" +
                "${state.lastSideEffectAt}|${state.updatedAt}"
    }

    /**
     * 反序列化；损坏/非法/自相矛盾的串返回 null（调用方按空状态处理并记录日志）。
     * 不接受 `alarmed=1` 且无 key 的状态。
     */
    fun decode(raw: String?): State? {
        if (raw.isNullOrBlank()) return null
        val parts = raw.split('|')
        if (parts.size < 5 || parts[0] != "v1") return null

        val alarmedFlag = parts[parts.size - 3]
        val last = parts[parts.size - 2].toLongOrNull() ?: return null
        val updated = parts[parts.size - 1].toLongOrNull() ?: return null
        if (alarmedFlag != "0" && alarmedFlag != "1") return null
        if (last < 0L || updated < 0L) return null

        val key = parts.subList(1, parts.size - 3).joinToString("|")
        if (key.isEmpty()) {
            if (alarmedFlag != "0") return null
            return State(null, false, last, updated)
        }
        if (!KEY_PATTERN.matches(key)) return null
        return State(key, alarmedFlag == "1", last, updated)
    }

    private val KEY_PATTERN = Regex("^(DROP|THRESHOLD)\\|-?\\d{1,10}\\|-?\\d{1,10}$")

    private fun makeKey(outcome: AlarmEvaluator.Outcome, temperatureX10: Int, humidityX10: Int): String =
        "${outcome.name}|$temperatureX10|$humidityX10"

    /** `lastSideEffectAt == 0` 表示从未产生副作用，允许触发；否则必须满 900 s */
    private fun floorElapsed(lastSideEffectAt: Long, nowMs: Long): Boolean =
        lastSideEffectAt <= 0L || nowMs - lastSideEffectAt >= SIDE_EFFECT_FLOOR_MS
}
