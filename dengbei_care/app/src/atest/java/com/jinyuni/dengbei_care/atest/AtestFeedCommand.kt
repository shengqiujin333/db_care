package com.jinyuni.dengbei_care.atest

/**
 * AA-007 A-4 / D-53..D-56：测试专用受控读数（APP-CI）的**纯逻辑**部分。
 *
 * 只做参数校验与规范化，不依赖任何 Android 类型，因此可在宿主机（`:app:testAtestUnitTest`）
 * 直接做确定性矩阵测试。真正的读数进入生产处理链由 [TestFeedReceiver] 完成。
 *
 * 该文件只随 `atest` 构建类型编译（`app/src/atest/`），A-FINAL（debug/release）不含其字节。
 */
object AtestFeedCommand {

    // ---- 显式组件广播的固定 action（设计 A-4 契约）----
    const val ACTION_ENABLE = "com.jinyuni.dengbei_care.atest.ENABLE"
    const val ACTION_FEED = "com.jinyuni.dengbei_care.atest.FEED"

    // ---- intent extras ----
    const val EXTRA_DEV_ID = "dev_id"
    const val EXTRA_T_X10 = "t_x10"
    const val EXTRA_H_X10 = "h_x10"
    const val EXTRA_TIME_SEC = "time_sec"
    const val EXTRA_SEQ = "seq"

    // ---- 取值域（设计 A-4：t_x10 ∈ [-400,1000]，h_x10 ∈ [0,1000]）----
    const val T_X10_MIN = -400
    const val T_X10_MAX = 1000
    const val H_X10_MIN = 0
    const val H_X10_MAX = 1000

    /** time_sec 合法窗：`[now - 3600, now]`（秒） */
    const val TIME_WINDOW_SEC = 3600L

    /** 日志里 seq 的最大保留长度（只用于关联，不参与业务语义） */
    private const val SEQ_MAX_LEN = 64

    /** 广播携带的原始参数（缺失用 null 表示，与“值非法”分开记原因） */
    data class Input(
        val devId: String?,
        val tX10: Int?,
        val hX10: Int?,
        val timeSec: Long?,
        val seq: String?
    )

    /** 校验通过的读数；温度/湿度按 ×0.1 还原，直接交给生产处理链 */
    data class Reading(
        val devId: String,
        val tX10: Int,
        val hX10: Int,
        val timeSec: Long,
        val seq: String?
    ) {
        val temperature: Double get() = tX10 / 10.0
        val humidity: Double get() = hX10 / 10.0
        val seqForLog: String get() = seq?.take(SEQ_MAX_LEN) ?: "-"
    }

    sealed class Result {
        data class Accept(val reading: Reading) : Result()
        data class Reject(val reason: String) : Result()
    }

    /** 拒绝原因（固定字符串，便于测试/证据逐项核对） */
    object Reason {
        const val NOT_ENABLED = "not_enabled"
        const val SERVICE_NOT_RUNNING = "service_not_running"
        const val BAD_DEV_ID = "bad_dev_id"
        const val UNBOUND = "unbound"
        const val MISSING_T = "missing_t"
        const val MISSING_H = "missing_h"
        const val T_OUT_OF_RANGE = "t_out_of_range"
        const val H_OUT_OF_RANGE = "h_out_of_range"
        const val TIME_OUT_OF_WINDOW = "time_out_of_window"
        const val TIME_DECREASING = "time_decreasing"
    }

    /**
     * 校验顺序固定：启用 → 服务在线 → dev_id 格式 → 已绑定 → 值存在/范围 → 时间窗 → 非递减。
     * 任一失败只返回 [Result.Reject]，调用方不得产生任何副作用。
     *
     * @param boundDevIds 当前已绑定设备 id 集合（大写，来自 MacIdBook）
     * @param lastInjectedTimeSec 同一设备上一次成功注入的 time_sec（无则 null）
     */
    fun validate(
        input: Input,
        feedEnabled: Boolean,
        serviceRunning: Boolean,
        boundDevIds: Set<String>,
        nowSec: Long,
        lastInjectedTimeSec: Long? = null
    ): Result {
        if (!feedEnabled) return Result.Reject(Reason.NOT_ENABLED)
        if (!serviceRunning) return Result.Reject(Reason.SERVICE_NOT_RUNNING)

        val devId = normalizeDevId(input.devId) ?: return Result.Reject(Reason.BAD_DEV_ID)
        if (!boundDevIds.contains(devId)) return Result.Reject(Reason.UNBOUND)

        val tX10 = input.tX10 ?: return Result.Reject(Reason.MISSING_T)
        val hX10 = input.hX10 ?: return Result.Reject(Reason.MISSING_H)
        if (tX10 < T_X10_MIN || tX10 > T_X10_MAX) return Result.Reject(Reason.T_OUT_OF_RANGE)
        if (hX10 < H_X10_MIN || hX10 > H_X10_MAX) return Result.Reject(Reason.H_OUT_OF_RANGE)

        // 省略 time_sec 时默认 now；只影响读数/窗口判定，不影响系统时钟
        val timeSec = input.timeSec ?: nowSec
        if (timeSec < nowSec - TIME_WINDOW_SEC || timeSec > nowSec) {
            return Result.Reject(Reason.TIME_OUT_OF_WINDOW)
        }
        // 同秒重放合法（相等放行），只有递减被拒（R11）
        if (lastInjectedTimeSec != null && timeSec < lastInjectedTimeSec) {
            return Result.Reject(Reason.TIME_DECREASING)
        }

        return Result.Accept(Reading(devId, tX10, hX10, timeSec, input.seq))
    }

    /** dev_id：8 位 HEX；统一转大写（与 MacIdBook 的存储形式一致），非法返回 null。 */
    fun normalizeDevId(raw: String?): String? {
        val s = raw?.trim() ?: return null
        if (s.length != 8) return null
        if (!s.matches(Regex("^[0-9A-Fa-f]{8}$"))) return null
        return s.uppercase()
    }
}
