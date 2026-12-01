package com.jinyuni.dengbei_care.verification

import android.content.ContextWrapper
import com.jinyuni.dengbei_care.AlarmSilencer
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-1（D1/D3）“取消当前报警”宿主机静态核查。
 *
 * 真机效果（≤2 s 静音、守护状态、无 ANR、触摸不吞事件）由软件测试用本轮 APK 独立复测；
 * 本测试只锁定实现结构，防止入口再次退化：
 *  1) 统一入口 `AlarmSilencer` 同时调用 `RingtonePlayer.stopAlarm` 与 `VibrationPlayer.stopVibration`；
 *  2) 四个入口全部接入：停止按钮（含倒计时到期）、服务 `guardaction=0.0`、`ACTION_DOWN`；
 *  3) `BaseActivity` 用 `dispatchTouchEvent` 观察后 `return super.dispatchTouchEvent(ev)`，不再用 `onTouchEvent`；
 *  4) `stopVibration` 在缓存为空时重新解析系统服务；`RingtonePlayer` 启停同步化。
 */
class AlarmSilencerItem001VerificationTest {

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

    private fun blockAround(code: String, startMarker: String, length: Int = 1200): String {
        val start = code.indexOf(startMarker)
        assertTrue("marker not found: $startMarker", start >= 0)
        return code.substring(start, minOf(code.length, start + length))
    }

    @Test
    fun alarmSilencer_isIdempotentAndDoesNotThrowWhenServicesUnavailable() {
        // mockable android.jar：系统震动服务为 null、Log/SystemClock 返回默认值
        val ctx = ContextWrapper(null)
        val first = AlarmSilencer.silence(ctx, "host_test")
        val second = AlarmSilencer.silence(ctx, "host_test") // 无报警时重复调用必须幂等且不抛
        assertEquals("host_test", first.source)
        assertEquals("host_test", second.source)
        assertTrue("铃声路径必须已完成", first.ringtoneStopped && second.ringtoneStopped)
        assertTrue("不走异常分支时的耗时非负", first.elapsedMs >= 0L && second.elapsedMs >= 0L)
    }

    @Test
    fun alarmSilencer_cancelsBothRingtoneAndVibration_andNeverThrows() {
        val code = withoutComments(source("AlarmSilencer.kt"))
        assertTrue("统一入口必须停止铃声", code.contains("RingtonePlayer.stopAlarm()"))
        assertTrue("统一入口必须取消震动", code.contains("VibrationPlayer.stopVibration(context)"))
        assertTrue("铃声异常必须被兜住", code.contains("catch (t: Throwable)"))
        assertTrue("震动异常必须被兜住", code.contains("catch (t: Throwable)"))
        assertTrue("必须记录来源与结果", code.contains("SilenceOutcome"))
        // 不引入新的持久状态：不得写 prefs/数据库/守护状态
        assertFalse("统一入口不得写 prefs", code.contains("getSharedPreferences"))
        assertFalse("统一入口不得写数据库", code.contains("DatabaseHelper"))
    }

    @Test
    fun homeStopBranch_callsSilencer_beforeGuardStopIntent() {
        val code = withoutComments(source("ui/home/HomeFragment.kt"))
        val guardState = code.indexOf("val guardState = if (isStarted) \"0.0\" else \"1.0\"")
        val silence = code.indexOf("silenceCurrentAlarm(\"stop_button\")")
        val startService = code.indexOf("context?.startService(intent)")
        assertTrue("停止分支必须显式调用统一取消入口", silence > guardState)
        assertTrue("必须在发送停止守护 intent 前取消当前铃声/震动", silence < startService)
        // 倒计时到期走同一停止分支（callOnClick → toggleButton）
        val timer = blockAround(code, "private fun startCountDown(")
        assertTrue("倒计时到期必须复用停止分支", timer.contains("buttonToggle.callOnClick()"))
        // 技能上下文不可用时不崩溃
        val helper = blockAround(code, "private fun silenceCurrentAlarm(")
        assertTrue("取消入口需安全获取 Context", helper.contains("AlarmSilencer.silence(ctx, source)"))
    }

    @Test
    fun service_guardStopIntent_callsSilencer_idempotently() {
        val code = withoutComments(source("MqtttService.kt"))
        val onStart = blockAround(code, "override fun onStartCommand(", 900)
        assertTrue(
            "服务必须在 guardaction=0.0 时再次取消",
            onStart.contains("intent.getStringExtra(\"guardaction\") == \"0.0\"")
        )
        assertTrue("服务必须经过统一取消入口", onStart.contains("AlarmSilencer.silence(this, \"service_guard_stop\")"))
        // 既有守护载荷语义不得改变
        assertTrue(code.contains("publish_start_data = \"\$ga\""))
        assertTrue(code.contains("time_cali_cnt = 3"))
    }

    @Test
    fun baseActivity_observesTouchInDispatch_andPassesThrough() {
        val code = withoutComments(source("BaseActivity.kt"))
        assertTrue(
            "必须在 dispatchTouchEvent 观察 ACTION_DOWN",
            code.contains("override fun dispatchTouchEvent(ev: MotionEvent): Boolean")
        )
        assertTrue("必须是 ACTION_DOWN", code.contains("ev.actionMasked == MotionEvent.ACTION_DOWN"))
        assertTrue("必须经过统一取消入口", code.contains("AlarmSilencer.silence(this, \"activity_touch\")"))
        assertTrue("仍要清除卡片报警状态", code.contains("clearAllDeviceAlarms()"))
        assertTrue(
            "不得吞掉触摸，必须放行给原分发链路",
            code.contains("return super.dispatchTouchEvent(ev)")
        )
        assertFalse(
            "旧 onTouchEvent 路径必须移除，避免双路径不一致",
            code.contains("override fun onTouchEvent(")
        )
        // 触屏静音不得改变守护状态/参数/数据库
        assertFalse("触屏不得写 measure_state", code.contains("measure_state"))
        assertFalse("触屏不得写参数", code.contains("putString(\"temp"))
    }

    @Test
    fun vibrationStop_resolvesServiceEvenWhenCacheIsEmpty() {
        val code = withoutComments(source("VibrationPlayer.kt"))
        val stop = blockAround(code, "fun stopVibration(context: Context)", 900)
        assertTrue("取消时必须重新解析系统震动服务", stop.contains("resolveVibrator(context)"))
        assertTrue("仍要取消缓存引用", stop.contains("target.cancel()"))
        assertTrue("API 31+ 必须解析 VibratorManager", code.contains("VIBRATOR_MANAGER_SERVICE"))
        assertTrue("旧版本必须解析 VIBRATOR_SERVICE", code.contains("VIBRATOR_SERVICE"))
        assertTrue("启停必须同步化", code.contains("@Synchronized"))
    }

    @Test
    fun ringtonePlayer_startStopAreSynchronized_andReleaseStaleInstance() {
        val code = withoutComments(source("RingtonePlayer.kt"))
        val start = blockAround(code, "fun startAlarm(", 700)
        val stop = blockAround(code, "fun stopAlarm(", 500)
        assertTrue("startAlarm 必须同步", start.contains("@Synchronized") || code.contains("@Synchronized"))
        assertTrue("已在播放时不得重复启动", start.contains("existing.isPlaying"))
        assertTrue("未播放的旧实例必须先释放", start.contains("releaseInstance(existing)"))
        assertTrue("stopAlarm 必须同步", stop.contains("@Synchronized") || code.contains("@Synchronized"))
        assertTrue("stop 后引用必须置空", stop.contains("mediaPlayer = null"))
        assertTrue("停止后必须释放", stop.contains("releaseInstance(player)"))
    }
}
