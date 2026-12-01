package com.jinyuni.dengbei_care.verification

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import com.jinyuni.dengbei_care.AlarmEpisodeStore
import com.jinyuni.dengbei_care.telemetry.AlarmEpisodeTracker
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-2（D2）实现侧自检：episode 状态持久化 + 服务接线。
 *
 * 本测试锁定：
 *  1) `AlarmEpisodeTracker` 无 Android 依赖（纯逻辑）；
 *  2) `AlarmEpisodeStore` 每设备一条 `MyPrefs` 新键、往返/损坏/过期/9 台上限、显式清除保留
 *     `lastSideEffectAt`，且不改既有键；
 *  3) `MqtttService` 已用 tracker 替换 `lastAlarmTime` 时间节流，只有 fire 且至少一个开关为 1
 *     才产生副作用，开关全 0 不消耗；守护动作触发 `clearEpisodes`；
 *  4) 紧急报警路径未接入 episode 去重，`alarm_events` 落库文案/类型不变。
 *
 * 真机重复报警/守护重启行为由软件测试用本轮 APK 独立复测，本测试不代替真机结论。
 */
class AlarmEpisodeDedupItem002VerificationTest {

    // ---------- 纯逻辑依赖边界 ----------

    @Test
    fun tracker_hasNoAndroidDependency() {
        val code = source("telemetry/AlarmEpisodeTracker.kt")
        assertFalse("纯逻辑模块不得 import android", code.contains("import android"))
        assertFalse("纯逻辑模块不得引用 android.", withoutComments(code).contains("android."))
    }

    // ---------- 持久化 ----------

    @Test
    fun store_roundTripUsesPerDeviceNewKey_andKeepsExistingKeys() {
        val prefs = FakeSharedPreferences()
        prefs.edit().putString("dev_6A002C00_tempdrop", "2").commit()
        val ctx = FakeContext(prefs)
        val state = AlarmEpisodeTracker.State(
            episodeKey = "THRESHOLD|234|358",
            episodeAlarmed = true,
            lastSideEffectAt = 111L,
            updatedAt = 222L
        )

        AlarmEpisodeStore.save(ctx, "6A002C00", state)

        assertEquals("alarm_episode_6A002C00", AlarmEpisodeStore.KEY_PREFIX + "6A002C00")
        assertEquals("MyPrefs", AlarmEpisodeStore.PREFS_NAME)
        assertEquals(state, AlarmEpisodeStore.load(ctx, "6A002C00", nowMs = 223L))
        assertEquals("2", prefs.getString("dev_6A002C00_tempdrop", null))
    }

    @Test
    fun store_missingState_loadsAsNull() {
        val ctx = FakeContext(FakeSharedPreferences())
        assertNull(AlarmEpisodeStore.load(ctx, "6A002C00", nowMs = 1_000L))
    }

    @Test
    fun store_corruptedState_isTreatedAsEmptyAndRemoved() {
        val prefs = FakeSharedPreferences()
        prefs.edit().putString("alarm_episode_6A002C00", "not-a-valid-state").commit()
        val ctx = FakeContext(prefs)

        assertNull(AlarmEpisodeStore.load(ctx, "6A002C00", nowMs = 1_000L))
        assertFalse(prefs.contains("alarm_episode_6A002C00"))
    }

    @Test
    fun store_expiredState_isTreatedAsEmptyAndRemoved() {
        val prefs = FakeSharedPreferences()
        val now = 10_000_000_000L
        val expired = AlarmEpisodeTracker.State(
            "THRESHOLD|234|358",
            true,
            lastSideEffectAt = now - 1_000L,
            updatedAt = now - AlarmEpisodeTracker.MAX_EPISODE_AGE_MS - 1
        )
        prefs.edit()
            .putString("alarm_episode_6A002C00", AlarmEpisodeTracker.encode(expired))
            .commit()
        val ctx = FakeContext(prefs)

        assertNull(AlarmEpisodeStore.load(ctx, "6A002C00", nowMs = now))
        assertFalse(prefs.contains("alarm_episode_6A002C00"))
    }

    @Test
    fun store_keyCountIsBoundedToNineDevices() {
        val prefs = FakeSharedPreferences()
        val ctx = FakeContext(prefs)

        for (i in 0 until AlarmEpisodeTracker.MAX_TRACKED_DEVICES) {
            AlarmEpisodeStore.save(
                ctx,
                String.format("6A002C%02X", i),
                AlarmEpisodeTracker.State("THRESHOLD|234|358", true, 1L + i, 1_000L + i)
            )
        }
        assertEquals(9, alarmEpisodeKeys(prefs).size)

        AlarmEpisodeStore.save(
            ctx,
            "6A002C09",
            AlarmEpisodeTracker.State("THRESHOLD|234|358", true, 10L, 2_000L)
        )

        val keys = alarmEpisodeKeys(prefs)
        assertEquals(AlarmEpisodeTracker.MAX_TRACKED_DEVICES, keys.size)
        assertFalse("最久未更新的条目应被淘汰", keys.contains("alarm_episode_6A002C00"))
        assertTrue(keys.contains("alarm_episode_6A002C09"))
    }

    @Test
    fun store_clearEpisodes_resetsKeyAndAlarmed_keepsLastSideEffectAt() {
        val prefs = FakeSharedPreferences()
        val ctx = FakeContext(prefs)
        val now = 5_000_000L
        val a = AlarmEpisodeTracker.State("THRESHOLD|234|358", true, 123L, now - 10_000L)
        val b = AlarmEpisodeTracker.State("DROP|250|400", false, 456L, now - 10_000L)
        prefs.edit()
            .putString("alarm_episode_6A002C00", AlarmEpisodeTracker.encode(a))
            .putString("alarm_episode_6A002C01", AlarmEpisodeTracker.encode(b))
            .putString("alarm_episode_BAD", "garbage")
            .commit()

        AlarmEpisodeStore.clearEpisodes(ctx, nowMs = now)

        val loadedA = AlarmEpisodeStore.load(ctx, "6A002C00", nowMs = now)
        val loadedB = AlarmEpisodeStore.load(ctx, "6A002C01", nowMs = now)
        assertNull(loadedA?.episodeKey)
        assertNull(loadedB?.episodeKey)
        assertFalse(loadedA!!.episodeAlarmed)
        assertFalse(loadedB!!.episodeAlarmed)
        assertEquals(123L, loadedA.lastSideEffectAt)
        assertEquals(456L, loadedB.lastSideEffectAt)
        assertEquals(now, loadedA.updatedAt)
        assertFalse("损坏条目应在清除时移除", prefs.contains("alarm_episode_BAD"))
    }

    // ---------- MqtttService 接线 ----------

    @Test
    fun service_usesEpisodeTrackerInsteadOfLastAlarmTimeThrottle() {
        val code = withoutComments(source("MqtttService.kt"))

        assertFalse("旧的 lastAlarmTime 时间节流必须移除", code.contains("lastAlarmTime"))
        assertFalse(code.contains("deviceHistory"))
        assertTrue(code.contains("AlarmEpisodeTracker.onEvaluation("))
        assertTrue(code.contains("AlarmEpisodeStore.load(applicationContext, devId, nowMs)"))
        assertTrue(code.contains("decision.fireSideEffect"))
        assertTrue(code.contains("AlarmEpisodeTracker.onSideEffectFired("))
        assertTrue(code.contains("AlarmEpisodeStore.save(applicationContext, devId, persisted)"))
        assertTrue(
            "守护开/关都是显式会话边界",
            code.contains("AlarmEpisodeStore.clearEpisodes(applicationContext)")
        )
        assertTrue(
            "守护门控来自既有 startData==1 语义",
            code.contains("guardOn = homeViewModel.startData.value == 1")
        )
    }

    @Test
    fun service_requiresFireDecisionAndEnabledSwitchBeforeSideEffects() {
        val code = withoutComments(source("MqtttService.kt"))

        assertTrue(code.contains("if (decision.fireSideEffect) {"))
        assertTrue(
            "开关全 0 时不产生副作用、不消耗 episode",
            code.contains("if (!vibrateWanted && !ringWanted) {") &&
                    code.contains("suppressed = \"switches_off\"")
        )
        assertTrue(code.contains("if (vibrateWanted) {"))
        assertTrue(code.contains("if (ringWanted) {"))
        assertTrue(
            "只有实际触发后才消费 episode",
            code.contains("persisted = AlarmEpisodeTracker.onSideEffectFired(persisted, nowMs)")
        )
    }

    @Test
    fun service_emergencyPathStaysOutsideEpisodeDedup() {
        val code = withoutComments(source("MqtttService.kt"))

        assertTrue(code.contains("if (verdict.outcome != AlarmEvaluator.Outcome.EMERGENCY) {"))
        assertTrue(
            "紧急路径仍每次独立触发且不经过普通 episode 副作用",
            code.contains("AlarmEmergent = verdict.outcome == AlarmEvaluator.Outcome.EMERGENCY")
        )
        // 紧急块内直接震动/铃声/通知，未调用 handleAlarmEpisode
        val emergencyBlock = blockAround(code, "if (AlarmEmergent) {", 700)
        assertTrue(emergencyBlock.contains("VibrationPlayer.vibratePhone"))
        assertTrue(emergencyBlock.contains("RingtonePlayer.startAlarm"))
        assertTrue(emergencyBlock.contains("sendAlarmNotification"))
        assertFalse(emergencyBlock.contains("handleAlarmEpisode"))
    }

    @Test
    fun service_alarmEventsSemanticsUnchanged() {
        val code = withoutComments(source("MqtttService.kt"))

        assertTrue(code.contains("ALARM_TYPE_DROP"))
        assertTrue(code.contains("ALARM_TYPE_THRESHOLD"))
        assertTrue(code.contains("ALARM_TYPE_EMERGENCY"))
        assertTrue(code.contains("\"温度湿度下降报警\" -> storeAlarmEvent("))
        assertTrue(code.contains("\"温湿度超限报警\" -> storeAlarmEvent("))
        assertTrue(code.contains("\"紧急报警，温度超过65度，谨防火灾\" -> storeAlarmEvent("))
    }

    @Test
    fun store_writesOnlyNewPrefsKey() {
        val code = withoutComments(source("AlarmEpisodeStore.kt"))
        assertTrue(code.contains("const val KEY_PREFIX = \"alarm_episode_\""))
        assertFalse("不得改写既有设备参数键", code.contains("\"dev_\""))
        assertFalse("不得直接操作数据库", code.contains("SQLite") || code.contains("DatabaseHelper"))
    }

    // ---------- helpers ----------

    private fun alarmEpisodeKeys(prefs: SharedPreferences): List<String> =
        prefs.all.keys.filter { it.startsWith(AlarmEpisodeStore.KEY_PREFIX) }

    private fun source(relative: String): String {
        val candidates = listOf(
            File("src/main/java/com/jinyuni/dengbei_care/$relative"),
            File("app/src/main/java/com/jinyuni/dengbei_care/$relative")
        )
        val file = candidates.firstOrNull { it.isFile }
            ?: error("source not found: $relative (cwd=${File(".").absolutePath})")
        return file.readText()
    }

    private fun withoutComments(text: String): String =
        text.replace(Regex("/\\*.*?\\*/", RegexOption.DOT_MATCHES_ALL), "")
            .replace(Regex("//.*"), "")

    private fun blockAround(code: String, startMarker: String, length: Int): String {
        val start = code.indexOf(startMarker)
        assertTrue("marker not found: $startMarker", start >= 0)
        return code.substring(start, minOf(code.length, start + length))
    }

    private class FakeContext(private val prefs: SharedPreferences) : ContextWrapper(null) {
        override fun getSharedPreferences(name: String?, mode: Int): SharedPreferences = prefs
        override fun getApplicationContext(): Context = this
    }

    /** 宿主机内存 SharedPreferences；只实现本模块使用到的语义。 */
    private class FakeSharedPreferences : SharedPreferences {
        private val values = mutableMapOf<String, Any?>()

        override fun getAll(): MutableMap<String, *> = HashMap(values)

        override fun getString(key: String?, defValue: String?): String? =
            if (values.containsKey(key)) values[key] as? String else defValue

        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? =
            @Suppress("UNCHECKED_CAST")
            if (values.containsKey(key)) values[key] as? MutableSet<String> else defValues

        override fun getInt(key: String?, defValue: Int): Int =
            (values[key] as? Int) ?: defValue

        override fun getLong(key: String?, defValue: Long): Long =
            (values[key] as? Long) ?: defValue

        override fun getFloat(key: String?, defValue: Float): Float =
            (values[key] as? Float) ?: defValue

        override fun getBoolean(key: String?, defValue: Boolean): Boolean =
            (values[key] as? Boolean) ?: defValue

        override fun contains(key: String?): Boolean = values.containsKey(key)

        override fun edit(): SharedPreferences.Editor = FakeEditor()

        override fun registerOnSharedPreferenceChangeListener(
            listener: SharedPreferences.OnSharedPreferenceChangeListener?
        ) = Unit

        override fun unregisterOnSharedPreferenceChangeListener(
            listener: SharedPreferences.OnSharedPreferenceChangeListener?
        ) = Unit

        private inner class FakeEditor : SharedPreferences.Editor {
            private val puts = mutableMapOf<String, Any?>()
            private val removes = mutableSetOf<String>()
            private var clearAll = false

            override fun putString(key: String?, value: String?) = apply { puts[key!!] = value }
            override fun putStringSet(key: String?, values: MutableSet<String>?) =
                apply { puts[key!!] = values }

            override fun putInt(key: String?, value: Int) = apply { puts[key!!] = value }
            override fun putLong(key: String?, value: Long) = apply { puts[key!!] = value }
            override fun putFloat(key: String?, value: Float) = apply { puts[key!!] = value }
            override fun putBoolean(key: String?, value: Boolean) = apply { puts[key!!] = value }
            override fun remove(key: String?) = apply { removes.add(key!!) }
            override fun clear() = apply { clearAll = true }

            override fun commit(): Boolean {
                if (clearAll) values.clear()
                removes.forEach { values.remove(it) }
                values.putAll(puts)
                return true
            }

            override fun apply() {
                commit()
            }
        }
    }
}
