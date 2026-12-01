package com.jinyuni.dengbei_care

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import com.jinyuni.dengbei_care.telemetry.AlarmEpisodeTracker

/**
 * 普通报警 episode 状态的持久化适配器（AA-007 A-2 / D-46）。
 *
 * - 每设备一条：`MyPrefs` 新键 `alarm_episode_<devId>`，值为
 *   [AlarmEpisodeTracker.encode]；**不写、不改任何既有键，不碰 SQLite**。
 * - 损坏/缺失/过期状态按空处理并记录日志，不崩溃、不永久抑制。
 * - 设备状态条数上限 [AlarmEpisodeTracker.MAX_TRACKED_DEVICES]（9），超限时淘汰最久未更新的
 *   一条，键数量有界。
 *
 * 本对象只做存取；判定语义在纯逻辑 [AlarmEpisodeTracker] 中。
 */
object AlarmEpisodeStore {

    const val PREFS_NAME = "MyPrefs"
    const val KEY_PREFIX = "alarm_episode_"

    private const val TAG = "AlarmEpisodeStore"

    /** 读取状态。缺失/损坏/过期时返回 null（损坏与过期会顺带清理该键，并记录日志）。 */
    fun load(context: Context, devId: String, nowMs: Long = System.currentTimeMillis()): AlarmEpisodeTracker.State? {
        val prefs = prefs(context)
        val key = KEY_PREFIX + devId
        val raw = try {
            prefs.getString(key, null)
        } catch (e: Exception) {
            Log.w(TAG, "alarm_episode load failed dev=$devId reason=${e.javaClass.simpleName}")
            return null
        } ?: return null

        val state = AlarmEpisodeTracker.decode(raw)
        if (state == null) {
            Log.w(TAG, "alarm_episode corrupted dev=$devId -> treated as empty")
            removeQuietly(prefs, key)
            return null
        }
        if (AlarmEpisodeTracker.isExpired(state, nowMs)) {
            Log.i(
                TAG,
                "alarm_episode expired dev=$devId updatedAt=${state.updatedAt} -> treated as empty"
            )
            removeQuietly(prefs, key)
            return null
        }
        return state
    }

    /** 写入状态；新设备键超过 9 台时先淘汰最久未更新的一条。失败只记日志。 */
    fun save(context: Context, devId: String, state: AlarmEpisodeTracker.State) {
        val prefs = prefs(context)
        val key = KEY_PREFIX + devId
        try {
            if (!prefs.contains(key)) {
                pruneIfNeeded(prefs, key)
            }
            val ok = prefs.edit().putString(key, AlarmEpisodeTracker.encode(state)).commit()
            if (!ok) Log.w(TAG, "alarm_episode save commit failed dev=$devId")
        } catch (e: Exception) {
            Log.w(TAG, "alarm_episode save failed dev=$devId reason=${e.javaClass.simpleName}")
        }
    }

    /**
     * 显式守护会话边界：清除全部设备的 episode key / 消费标记，保留各自 `lastSideEffectAt`
     * （900 s floor 继续生效）。过期或损坏条目直接删除，键数量保持有界。
     */
    fun clearEpisodes(context: Context, nowMs: Long = System.currentTimeMillis()) {
        val prefs = prefs(context)
        try {
            val editor = prefs.edit()
            var cleared = 0
            var removed = 0
            prefs.all.forEach { (key, value) ->
                if (!key.startsWith(KEY_PREFIX)) return@forEach
                val state = (value as? String)?.let { AlarmEpisodeTracker.decode(it) }
                if (state == null || AlarmEpisodeTracker.isExpired(state, nowMs)) {
                    editor.remove(key)
                    removed++
                } else {
                    editor.putString(key, AlarmEpisodeTracker.encode(AlarmEpisodeTracker.cleared(state, nowMs)))
                    cleared++
                }
            }
            if (!editor.commit()) {
                Log.w(TAG, "alarm_episode clear commit failed")
            } else {
                Log.i(TAG, "alarm_episode cleared=$cleared removed=$removed")
            }
        } catch (e: Exception) {
            Log.w(TAG, "alarm_episode clear failed reason=${e.javaClass.simpleName}")
        }
    }

    /** 超限时删除 updatedAt 最旧的一条；损坏条目优先删除。 */
    private fun pruneIfNeeded(prefs: SharedPreferences, incomingKey: String) {
        val episodeKeys = prefs.all.keys.filter { it.startsWith(KEY_PREFIX) && it != incomingKey }
        if (episodeKeys.size < AlarmEpisodeTracker.MAX_TRACKED_DEVICES) return

        var oldestKey: String? = null
        var oldestUpdatedAt = Long.MAX_VALUE
        episodeKeys.forEach { key ->
            val state = (prefs.all[key] as? String)?.let { AlarmEpisodeTracker.decode(it) }
            if (state == null) {
                oldestKey = key
                oldestUpdatedAt = Long.MIN_VALUE
                return@forEach
            }
            if (state.updatedAt < oldestUpdatedAt) {
                oldestUpdatedAt = state.updatedAt
                oldestKey = key
            }
        }
        oldestKey?.let { key ->
            prefs.edit().remove(key).commit()
            Log.i(TAG, "alarm_episode pruned key=$key (max=${AlarmEpisodeTracker.MAX_TRACKED_DEVICES})")
        }
    }

    private fun removeQuietly(prefs: SharedPreferences, key: String) {
        try {
            prefs.edit().remove(key).commit()
        } catch (e: Exception) {
            Log.w(TAG, "alarm_episode remove failed reason=${e.javaClass.simpleName}")
        }
    }

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
}
