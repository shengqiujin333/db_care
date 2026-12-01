package com.jinyuni.dengbei_care

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log

/**
 * 报警震动播放器。
 *
 * 说明（AA-007 A-1 / D-43）：
 *  - `vibratePhone` 与 `stopVibration` 同步化，避免启停竞态导致残留震动；
 *  - `stopVibration` **不依赖非空缓存引用**：即使进程重启 / 系统服务重建导致缓存为空，
 *    也会重新从 `VibratorManager` / `Vibrator` 解析并 `cancel()`；
 *  - 两个方法都**不向外抛异常**，系统服务不可用时只记日志。
 */
object VibrationPlayer {
    private const val TAG = "VibrationPlayer"
    private var vibrator: Vibrator? = null

    /**
     * 震动手机。
     *
     * @param context 上下文
     * @param duration 震动持续时间（毫秒）
     */
    @Synchronized
    @Suppress("DEPRECATION")
    fun vibratePhone(context: Context, duration: Long, repeat: Boolean = false) {
        try {
            val v = resolveVibrator(context) ?: run {
                Log.w(TAG, "vibrator service unavailable")
                return
            }
            vibrator = v

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                // API 26 及以上，使用 VibrationEffect.createWaveform 实现循环或自定义震动模式
                val vibrationPattern = longArrayOf(0, 500, 1000) // 震动500ms，停1秒
                val repeatIndex = if (repeat) 0 else -1 // 0 表示从头开始循环，-1 表示不循环

                val vibrationEffect = VibrationEffect.createWaveform(vibrationPattern, repeatIndex)
                v.vibrate(vibrationEffect)
            } else {
                // API 26 以下，使用老的 vibrate 方法模拟震动模式
                if (repeat) {
                    val vibrationPattern = longArrayOf(0, 500, 1000) // 震动500ms，停1秒
                    v.vibrate(vibrationPattern, 0) // 0 表示从头开始循环
                } else {
                    v.vibrate(duration)
                }
            }
        } catch (t: Throwable) {
            Log.w(TAG, "vibratePhone failed: ${t.message}")
        }
    }

    /**
     * 取消震动。同步、幂等、不向外抛异常。
     *
     * 先取消缓存引用，再重新解析系统服务并取消：进程重启/服务重建后的新引用同样生效。
     */
    @Synchronized
    fun stopVibration(context: Context) {
        val cached = vibrator
        vibrator = null

        // 缓存为空（进程重启 / 服务重建）时也必须能取消，因此总是重新解析一次
        val resolved = resolveVibrator(context)

        val targets = ArrayList<Vibrator>(2)
        if (cached != null) targets.add(cached)
        if (resolved != null && resolved !== cached) targets.add(resolved)

        if (targets.isEmpty()) {
            Log.w(TAG, "stopVibration: no vibrator service available")
            return
        }
        for (target in targets) {
            try {
                target.cancel()
            } catch (t: Throwable) {
                Log.w(TAG, "stopVibration cancel failed: ${t.message}")
            }
        }
    }

    /**
     * 解析系统震动服务。API 31+ 用 `VibratorManager.defaultVibrator`，以下用旧 `VIBRATOR_SERVICE`。
     */
    @Suppress("DEPRECATION")
    private fun resolveVibrator(context: Context): Vibrator? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Android 12 (API 31) 及以上版本
                (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
            } else {
                // Android 12 以下版本
                context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
        } catch (t: Throwable) {
            Log.w(TAG, "resolveVibrator failed: ${t.message}")
            null
        }
    }
}
