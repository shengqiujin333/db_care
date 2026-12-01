package com.jinyuni.dengbei_care

import android.content.Context
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.util.Log

/**
 * 报警铃声播放器。
 *
 * 说明（AA-007 A-1 / D-43）：`startAlarm` 与 `stopAlarm` 都在对象锁内执行，
 * 避免“BLE/MQTT 回调线程启动”与“UI 线程停止”并发时出现残留播放或野引用。
 * 两个方法都**不向外抛异常**，任何失败只记日志并保持静默降级。
 */
object RingtonePlayer {
    private const val TAG = "RingtonePlayer"
    private var mediaPlayer: MediaPlayer? = null

    /**
     * 开始播放报警声。
     *
     * 若已有未在播放的旧实例（已停止/准备失败），先释放再创建新实例，避免实例泄漏。
     *
     * @param context 上下文
     * @param loop 是否循环播放
     */
    @Synchronized
    fun startAlarm(context: Context, loop: Boolean = true) {
        try {
            val existing = mediaPlayer
            if (existing != null && existing.isPlaying) return  // 已经在播放，避免重复启动

            // 旧实例存在但未播放（可能已 stop 未 release），先释放
            if (existing != null) {
                releaseInstance(existing)
                mediaPlayer = null
            }

            // 获取默认铃声的URI（可能为 null）
            val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                ?: run {
                    Log.w(TAG, "no default alarm/notification uri available")
                    return
                }

            // 使用 MediaPlayer 播放铃声；create 失败返回 null，必须显式判空
            val player = MediaPlayer.create(context, alarmUri) ?: run {
                Log.w(TAG, "MediaPlayer.create returned null for $alarmUri")
                return
            }
            try {
                player.isLooping = loop
                player.start()
            } catch (t: Throwable) {
                releaseInstance(player)
                throw t
            }
            mediaPlayer = player
        } catch (t: Throwable) {
            Log.w(TAG, "startAlarm failed: ${t.message}")
            releaseQuietly()
        }
    }

    /**
     * 停止播放报警声并释放实例。同步、幂等、不向外抛异常。
     */
    @Synchronized
    fun stopAlarm() {
        val player = mediaPlayer
        mediaPlayer = null
        if (player == null) return
        try {
            if (player.isPlaying) {
                player.stop()
            }
        } catch (t: Throwable) {
            Log.w(TAG, "stopAlarm stop failed: ${t.message}")
        }
        releaseInstance(player)
    }

    /** 释放单个实例（调用方已持有对象锁）。 */
    private fun releaseInstance(player: MediaPlayer) {
        try {
            player.release()
        } catch (t: Throwable) {
            Log.w(TAG, "release failed: ${t.message}")
        }
    }

    @Synchronized
    private fun releaseQuietly() {
        val player = mediaPlayer
        mediaPlayer = null
        if (player != null) {
            releaseInstance(player)
        }
    }
}
