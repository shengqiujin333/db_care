package com.jinyuni.dengbei_care.diag

import android.util.Log

/**
 * 单个 BLE 读取周期的汇总（AA-007 A-3 / D6-a）。
 *
 * D6-a 的现场事实是“8 次成功 / 10 次达最大重试失败”，但只有逐次 `link_state` 行，
 * 没有“一个完整读取周期”的 attempts/终态/耗时视图。本对象只做汇总统计：
 *  - 不改变重试次数（`maxAttempts=5`）、重试间隔、`withTimeout` 超时、MTU 请求值、
 *    连接/读取门控、入库或上传；
 *  - 不产生额外 BLE/GATT 流量；
 *  - 汇总日志写入失败不得影响读取周期。
 *
 * 固定格式（logcat tag [TAG]，每周期一行）：
 * `BleCycleSummary attempts=<n> final=<DATA_OK|GATEWAY_NO_*|READ_*|CONNECT_FAILED> elapsedMs=<ms>
 *  mtu=<n|na> valueSize=<n|na> devCount=<n|na>`
 *
 * `mtu/valueSize/devCount` 只在本次周期内实际取得时才有值，否则写 `na`（不沿用上一次周期的旧值）。
 */
object BleCycleSummary {

    const val TAG = "BleCycleSummary"

    /** 字段不可得时的固定 token。 */
    const val NA = "na"

    /** 周期内没有任何终态被设置时的兜底终态（正常路径不应出现）。 */
    const val FINAL_UNKNOWN = "UNKNOWN"

    /**
     * 非终态（过程中的中间态）：只用于首页链路条的过渡显示，**不得**成为周期汇总的 `final`。
     *
     * 现场缺陷（EV-SW-ALM-DIAG-20261202 §5）：读取成功的周期汇总成 `final=CONNECTING`，
     * 成功周期因此无法从汇总里识别。这里把中间态从累加器中排除，使 `final` 只可能是
     * `DATA_OK`/`GATEWAY_NO_*`/`READ_*`/`CONNECT_FAILED` 等终态码（或兜底 [FINAL_UNKNOWN]）。
     */
    val TRANSIENT_STATES: Set<String> = setOf("CONNECTING")

    /** 该状态是否为周期终态（供累加器与宿主机断言复用）。 */
    fun isTerminalState(state: String): Boolean =
        state.isNotBlank() && state !in TRANSIENT_STATES

    data class Summary(
        val attempts: Int,
        val finalState: String,
        val elapsedMs: Long,
        val mtu: Int?,
        val valueSize: Int?,
        val devCount: Int?
    )

    /** 稳定单行格式（纯函数，便于宿主机断言）。 */
    fun line(s: Summary): String =
        "BleCycleSummary attempts=${s.attempts} final=${s.finalState} elapsedMs=${s.elapsedMs}" +
                " mtu=${s.mtu ?: NA} valueSize=${s.valueSize ?: NA} devCount=${s.devCount ?: NA}"

    /** 汇总输出（独立保护：日志失败不影响读取周期）。 */
    fun emit(s: Summary) {
        try {
            Log.i(TAG, line(s))
        } catch (t: Throwable) {
            // 只观察，不改业务结果
        }
    }
}

/**
 * 一个 BLE 读取周期的观测累加器（纯逻辑，无 Android 依赖，可宿主机测试）。
 *
 * [finalState] 取“本周期最后一次被设置的终态”：读取成功后的任何失败都会被计入，
 * 因此与首页链路条最终显示的终态一致；中间态（[BleCycleSummary.TRANSIENT_STATES]，如
 * `CONNECTING`）被忽略，不会残留在汇总里。早退路径（未配置网关/权限不足/容量超限/蓝牙占用）
 * 也会记录它们已存在的链路状态码（`GATEWAY_UNSET`/`BINDING_CAPACITY_EXCEEDED`/`CONNECT_FAILED`）。
 *
 * 线程可见性：同一个周期里，`mtu/valueSize/devCount/终态` 由 BLE GATT 回调线程写入，
 * 汇总行由读取协程在 `finally` 中读取。字段均为 `@Volatile`，避免跨线程读到旧值而丢终态
 * （EV-SW-ALM-DIAG-20261202 §5.2 线程备注）。
 */
class BleCycleTracker(private val startMs: Long = System.currentTimeMillis()) {

    /** 仅由读取协程递增，`@Volatile` 保证汇总读取可见性。 */
    @Volatile
    var attempts: Int = 0
        private set

    @Volatile
    var finalState: String? = null
        private set

    @Volatile
    var mtu: Int? = null
        private set

    @Volatile
    var valueSize: Int? = null
        private set

    @Volatile
    var devCount: Int? = null
        private set

    fun onAttempt() {
        attempts++
    }

    /**
     * 记录本周期终态；最后一次生效。空串与中间态（`CONNECTING`）忽略，
     * 保证 `final` 只可能是终态码。
     */
    fun onLinkState(state: String) {
        if (BleCycleSummary.isTerminalState(state)) finalState = state
    }

    /** 本次周期实际协商到的 MTU。 */
    fun onMtu(negotiated: Int) {
        mtu = negotiated
    }

    /** 本次周期读回调返回的字节数（仅在实际取得时记录）。 */
    fun onValueSize(size: Int?) {
        if (size != null && size >= 0) valueSize = size
    }

    /** 本次周期解出的设备数（`devCount`；仅在实际解出时记录）。 */
    fun onDevCount(count: Int?) {
        if (count != null && count >= 0) devCount = count
    }

    fun summary(
        nowMs: Long = System.currentTimeMillis(),
        fallbackState: String = BleCycleSummary.FINAL_UNKNOWN
    ): BleCycleSummary.Summary = BleCycleSummary.Summary(
        attempts = attempts,
        finalState = finalState ?: fallbackState,
        elapsedMs = (nowMs - startMs).coerceAtLeast(0L),
        mtu = mtu,
        valueSize = valueSize,
        devCount = devCount
    )
}
