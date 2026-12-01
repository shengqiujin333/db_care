package com.jinyuni.dengbei_care

import android.content.Context
import android.os.SystemClock
import android.util.Log

/**
 * 统一的“取消当前报警”入口（AA-007 A-1 / D-41）。
 *
 * 任何用户可见的停止动作都必须经过这里：
 *  - 首页「停止」按钮（HomeFragment 停止分支，含守护倒计时到期）
 *  - 服务收到 `START_STOP_GUARD` 且 `guardaction == "0.0"`
 *  - `BaseActivity.dispatchTouchEvent` 的 `ACTION_DOWN`（任意页面触屏）
 *
 * 约束：
 *  - **不向外抛异常**（含 Error），播放器/震动服务不可用时只记日志并继续；
 *  - **可重复调用**，无报警时调用为幂等空操作；
 *  - 只取消当前正在播放的铃声与震动，不改变守护状态、参数、数据库或告警判定；
 *  - 紧急（>65 ℃）在下一次读数仍会再次提醒（现状安全行为，不在本项改变）。
 */
object AlarmSilencer {

    private const val TAG = "AlarmSilencer"

    /**
     * 一次取消尝试的结果，仅用于日志/诊断，不携带业务状态。
     */
    data class SilenceOutcome(
        val source: String,
        val ringtoneStopped: Boolean,
        val vibrationCancelAttempted: Boolean,
        val elapsedMs: Long
    )

    /**
     * 停止当前铃声与震动。
     *
     * @param context 用于重新解析系统震动服务（进程重启/服务重建后缓存为空也能 cancel）
     * @param source 调用来源，写入日志便于现场核对：stop_button / service_guard_stop / activity_touch
     */
    @JvmStatic
    fun silence(context: Context, source: String): SilenceOutcome {
        val startMs = SystemClock.elapsedRealtime()

        var ringtoneStopped = false
        var vibrationCancelAttempted = false

        // 第一步：停止并释放铃声。RingtonePlayer 内部同步且不抛异常，这里再兜一层。
        try {
            RingtonePlayer.stopAlarm()
            ringtoneStopped = true
        } catch (t: Throwable) {
            Log.w(TAG, "stopAlarm failed (source=$source): ${t.message}")
        }

        // 第二步：取消震动。播放器/服务不可用时只记日志，不影响铃声已停止的事实。
        try {
            VibrationPlayer.stopVibration(context)
            vibrationCancelAttempted = true
        } catch (t: Throwable) {
            Log.w(TAG, "stopVibration failed (source=$source): ${t.message}")
        }

        val outcome = SilenceOutcome(
            source = source,
            ringtoneStopped = ringtoneStopped,
            vibrationCancelAttempted = vibrationCancelAttempted,
            elapsedMs = SystemClock.elapsedRealtime() - startMs
        )
        Log.i(
            TAG,
            "silence source=${outcome.source} ringtoneStopped=${outcome.ringtoneStopped} " +
                "vibrationCancelAttempted=${outcome.vibrationCancelAttempted} " +
                "elapsedMs=${outcome.elapsedMs}"
        )
        return outcome
    }
}
