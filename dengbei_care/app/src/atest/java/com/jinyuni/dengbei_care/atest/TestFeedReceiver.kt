package com.jinyuni.dengbei_care.atest

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.jinyuni.dengbei_care.BuildConfig
import com.jinyuni.dengbei_care.MacIdBook
import com.jinyuni.dengbei_care.MqtttService
import java.lang.ref.WeakReference
import java.util.concurrent.Executors

/**
 * AA-007 A-4（APP-CI，仅测试包 `atest`）：受控读数入口。
 *
 * - 显式组件广播 `com.jinyuni.dengbei_care/.atest.TestFeedReceiver`：
 *   `com.jinyuni.dengbei_care.atest.ENABLE`（开启，进程内存开关）与
 *   `com.jinyuni.dengbei_care.atest.FEED`（注入一条结构化读数）。
 * - 合法读数复用 **BLE 解码之后** 的同一生产处理链
 *   [MqtttService.processTemperatureHumidityData]，因此参数加载、AlarmEvaluator、episode 判定、
 *   `alarm_events`、本地库、卡片/详情与副作用一致；只额外 `skipCloudUpload=true`，避免测试值写入既有服务。
 * - 证据层级固定为 App 读取级（AA-007 记 L1；TD-MOB-001 记 L2a）：不产生 BLE/GATT/433 流量，
 *   不改变 GatewayReadState，不写网关缓存，不证明传感器判定。
 *
 * 默认关闭：每次进程启动后必须先发 ENABLE；服务被销毁/重建后开关自动复位，需重新 ENABLE。
 * 本类与 `AtestFeedCommand` 只存在于 `app/src/atest/`，A-FINAL 不含其字节。
 */
class TestFeedReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        // 防御性校验：非 atest 构建即使被打入也不会生效
        if (!BuildConfig.ATEST_INGEST) {
            Log.w(TAG, "ATEST_FEED reject reason=not_test_build")
            return
        }

        // 任何广播处理异常（含 extras 类型不匹配）都只能记日志：测试入口不得让 App 崩溃
        try {
            when (intent.action) {
                AtestFeedCommand.ACTION_ENABLE -> {
                    synchronized(lock) {
                        val service = MqtttService.current()
                        feedEnabled = true
                        enabledHadService = service != null
                        enabledServiceRef = service?.let { WeakReference(it) }
                        lastInjectedTimeSec.clear()
                    }
                    Log.i(TAG, "ATEST_ENABLE ok ingest=${BuildConfig.ATEST_INGEST}")
                }

                AtestFeedCommand.ACTION_FEED -> handleFeed(context, intent)

                else -> Log.w(TAG, "ATEST_FEED reject reason=unknown_action action=${intent.action}")
            }
        } catch (e: Exception) {
            Log.w(TAG, "ATEST_FEED reject reason=internal_error detail=${e.javaClass.simpleName}")
        }
    }

    private fun handleFeed(context: Context, intent: Intent) {
        val service = MqtttService.current()

        // 服务重建/销毁后开关复位（设计 A-4：进程死亡/服务重建即复位）
        var resetDetail: String? = null
        synchronized(lock) {
            if (feedEnabled && enabledHadService) {
                val held = enabledServiceRef?.get()
                if (held == null || (service != null && held !== service)) {
                    feedEnabled = false
                    enabledServiceRef = null
                    enabledHadService = false
                    resetDetail = if (held == null) "service_gone" else "service_recreated"
                }
            } else if (feedEnabled && service != null) {
                // ENABLE 时服务尚未运行：由首个在线服务接管
                enabledHadService = true
                enabledServiceRef = WeakReference(service)
            }
        }
        if (resetDetail != null) {
            Log.w(TAG, "ATEST_FEED reject reason=not_enabled detail=$resetDetail")
            return
        }

        // extras 类型不匹配（如 --es t_x10 abc）会抛 ClassCastException：按非法输入拒绝，不崩溃
        val input = try {
            AtestFeedCommand.Input(
                devId = intent.getStringExtra(AtestFeedCommand.EXTRA_DEV_ID),
                tX10 = if (intent.hasExtra(AtestFeedCommand.EXTRA_T_X10)) {
                    intent.getIntExtra(AtestFeedCommand.EXTRA_T_X10, Int.MIN_VALUE)
                } else null,
                hX10 = if (intent.hasExtra(AtestFeedCommand.EXTRA_H_X10)) {
                    intent.getIntExtra(AtestFeedCommand.EXTRA_H_X10, Int.MIN_VALUE)
                } else null,
                timeSec = if (intent.hasExtra(AtestFeedCommand.EXTRA_TIME_SEC)) {
                    intent.getLongExtra(AtestFeedCommand.EXTRA_TIME_SEC, Long.MIN_VALUE)
                } else null,
                seq = intent.getStringExtra(AtestFeedCommand.EXTRA_SEQ)
            )
        } catch (e: Exception) {
            Log.w(TAG, "ATEST_FEED reject reason=bad_extra_type detail=${e.javaClass.simpleName}")
            return
        }

        val appContext = context.applicationContext
        // 单线程串行执行：校验（含非递减）与生产处理链保持注入顺序，避免并发广播乱序
        feedExecutor.execute {
            try {
                val boundIds = MacIdBook.all(appContext).map { it.first }.toSet()
                val nowSec = System.currentTimeMillis() / 1000
                // 与 validate() 的规范化规则一致（trim + 大写），否则带空白/小写的同一设备可绕过非递减校验
                val lastInjected = AtestFeedCommand.normalizeDevId(input.devId)?.let { key ->
                    synchronized(lock) { lastInjectedTimeSec[key] }
                }

                val result = AtestFeedCommand.validate(
                    input = input,
                    feedEnabled = synchronized(lock) { feedEnabled },
                    serviceRunning = MqtttService.current() != null,
                    boundDevIds = boundIds,
                    nowSec = nowSec,
                    lastInjectedTimeSec = lastInjected
                )

                when (result) {
                    is AtestFeedCommand.Result.Reject ->
                        Log.w(TAG, "ATEST_FEED reject reason=${result.reason} seq=${input.seq ?: "-"}")

                    is AtestFeedCommand.Result.Accept -> {
                        val reading = result.reading
                        val target = MqtttService.current()
                        if (target == null) {
                            Log.w(
                                TAG,
                                "ATEST_FEED reject reason=${AtestFeedCommand.Reason.SERVICE_NOT_RUNNING}" +
                                        " seq=${reading.seqForLog}"
                            )
                            return@execute
                        }
                        synchronized(lock) { lastInjectedTimeSec[reading.devId] = reading.timeSec }
                        Log.i(
                            TAG,
                            "ATEST_FEED accept dev=${reading.devId} t=${reading.tX10} h=${reading.hX10}" +
                                    " time=${reading.timeSec} seq=${reading.seqForLog} layer=reading"
                        )
                        // 与 BLE 解码后的生产入口同一点；只跳过云上传
                        target.processTemperatureHumidityData(
                            reading.devId,
                            reading.temperature,
                            reading.humidity,
                            reading.timeSec,
                            skipCloudUpload = true
                        )
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "ATEST_FEED error ${e.javaClass.simpleName}: ${e.message}")
            }
        }
    }

    companion object {
        private const val TAG = "AtestFeed"

        private val lock = Any()
        private val feedExecutor = Executors.newSingleThreadExecutor()

        /** 进程内存开关，默认 false；进程死亡即复位 */
        @Volatile
        private var feedEnabled = false

        /** ENABLE 时是否已有运行中的服务，以及该服务实例（用于识别“服务重建”） */
        private var enabledHadService = false
        private var enabledServiceRef: WeakReference<MqtttService>? = null

        /** 每设备最近一次成功注入的 time_sec，用于非递减校验（只影响测试入口，不写 prefs） */
        private val lastInjectedTimeSec = HashMap<String, Long>()

        /** 仅供宿主机/调试确认开关状态（不改变业务语义） */
        fun isFeedEnabled(): Boolean = synchronized(lock) { feedEnabled }
    }
}
