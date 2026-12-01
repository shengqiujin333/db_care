package com.jinyuni.dengbei_care

//import org.eclipse.paho.android.service.AlarmPingSender;
//import kotlinx.coroutines.flow.internal.NoOpContinuation.context
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import androidx.annotation.RequiresPermission
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.github.mikephil.charting.data.Entry
import com.jinyuni.dengbei_care.ble.BlePermissionPolicy
import com.jinyuni.dengbei_care.ble.LinkReason
import com.jinyuni.dengbei_care.ble.PermissionNeed
import com.jinyuni.dengbei_care.ble.Policy
import com.jinyuni.dengbei_care.cloud.CloudConfig
import com.jinyuni.dengbei_care.cloud.CloudUploadRepository
import com.jinyuni.dengbei_care.cloud.PrefsUploadGate
import com.jinyuni.dengbei_care.cloud.RetrofitUploadApi
import com.jinyuni.dengbei_care.cloud.SqliteUploadOutboxStore
import com.jinyuni.dengbei_care.cloud.UploadOutbox
import com.jinyuni.dengbei_care.diag.BleCycleSummary
import com.jinyuni.dengbei_care.diag.BleCycleTracker
import com.jinyuni.dengbei_care.diag.NotificationAudit
import com.jinyuni.dengbei_care.protocol.GatewayFrameCodec
import com.jinyuni.dengbei_care.protocol.GatewayIdentity
import com.jinyuni.dengbei_care.protocol.GatewayReadGuard
import com.jinyuni.dengbei_care.protocol.GatewayReadState
import com.jinyuni.dengbei_care.telemetry.AlarmEpisodeTracker
import com.jinyuni.dengbei_care.telemetry.AlarmEvaluator
import com.jinyuni.dengbei_care.telemetry.BleBatchForwarding
import com.jinyuni.dengbei_care.telemetry.BleObservation
import com.jinyuni.dengbei_care.telemetry.ReadingAttribution
import com.jinyuni.dengbei_care.telemetry.SensorCadence
import com.jinyuni.dengbei_care.ui.home.HomeViewModel
import com.jinyuni.dengbei_care.ui.notifications.NotificationsViewModel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.selects.onTimeout
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.eclipse.paho.android.service.MqttAndroidClient
import org.eclipse.paho.android.service.MqttService
import org.eclipse.paho.client.mqttv3.IMqttActionListener
import org.eclipse.paho.client.mqttv3.IMqttDeliveryToken
import org.eclipse.paho.client.mqttv3.IMqttToken
import org.eclipse.paho.client.mqttv3.MqttCallback
import org.eclipse.paho.client.mqttv3.MqttConnectOptions
import org.eclipse.paho.client.mqttv3.MqttException
import org.eclipse.paho.client.mqttv3.MqttMessage
import java.security.KeyStore
import java.security.cert.CertificateFactory
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.spec.SecretKeySpec
import javax.net.ssl.SSLContext
import javax.net.ssl.TrustManagerFactory

data class HumidityTemperatureData(
    val timestamp: Long,
    val temperature: Double,
    val humidity: Double
)




data class ParsedFrameRaw(
    val gatewayIdHex: String,        // 形如 "3C:1A:40:7A:4E:E0"
    val devCount: Int,
    val payloadsRaw8: List<ByteArray>// 每设备 8 字节原始有效载荷
)

data class DeviceReadingV3(
    val devIdBytes: ByteArray,   // 原始4字节（大端）
    val devIdHex: String,        // 形如 "0C:11:82:24"
    val humidityPct: Double,     // 湿度（×0.1）
    val temperatureC: Double     // 温度（×0.1），如需有符号可改成 s16be
)

// 注：BLE 聚合帧的读数类型与解码已由 protocol/GatewayFrameCodec 提供
//（GatewayFrameCodec.Result / GatewayFrameCodec.SensorSample），此处不再保留第二套定义。


class MqtttService : MqttService() {
    private lateinit var mqttClient: MqttAndroidClient
    private val NOTIFICATION_ID = 1
    private val CHANNEL_ID = "MqttServiceChannel"
    // 平台 broker 地址集中于 cloud/CloudConfig（阿里云；旧京东云主机已退役）
    private val serverUri = CloudConfig.MQTT_BROKER_URI
    private val clientId = "android_client"
    private var rtopic0 = "/topic/get_0123"
    private var rtopic1 = "/topic/get_01234"
    private var stopic0 = "/topic/get_0123"
    private val serviceScope = CoroutineScope(Dispatchers.IO + Job())
    private val reconnectInterval: Long = 1000*300
    private val publishInterval = 10000L // 10 秒
    private val publishTopic = "/topic/test0"
//    private val publishMessage = "hello world"
    private lateinit var homeViewModel: HomeViewModel
    private lateinit var prefs: SharedPreferences
    private lateinit var notificationViewModel: NotificationsViewModel
    var device_mac:String = ""
    private val GW_WRITE_UUID    = UUID.fromString("0000ffe3-0000-1000-8000-00805F9B34FB")
    private val GW_SERVICE_UUID  = UUID.fromString("0000ffe0-0000-1000-8000-00805F9B34FB")


    private lateinit var readbackdata:String
    private lateinit var readbacktopic:String

    val APP_AES_KEY16 = byteArrayOf(
        0x91.toByte(), 0x4E.toByte(), 0x03.toByte(), 0xB7.toByte(),
        0xC2.toByte(), 0x5A.toByte(), 0x88.toByte(), 0x1D.toByte(),
        0xF4.toByte(), 0x60.toByte(), 0x7B.toByte(), 0x2E.toByte(),
        0xA9.toByte(), 0x17.toByte(), 0x6C.toByte(), 0x55.toByte()
    )

    // 普通报警 episode 的并发保护：BLE 与 MQTT 回调线程可能同时处理读数，
    // “读状态→判定→副作用→写状态”必须在同一临界区内完成，避免同一 episode 双触发。
    private val alarmEpisodeLock = Any()

    // 云上传编排(待发箱 + 上传):门控/幂等/退避/独立作用域均在其内部,失败不影响 BLE/MQTT 主链路
    private val uploadRepository: CloudUploadRepository by lazy {
        CloudUploadRepository(
            api = RetrofitUploadApi(),
            outbox = UploadOutbox(
                SqliteUploadOutboxStore(DatabaseHelperInstance.getDatabaseHelper(applicationContext))
            ),
            gate = PrefsUploadGate(prefs)
        )
    }

    /**
     * 单设备的报警参数快照。processTemperatureHumidityData 每次调用时从
     * DeviceParamsBook 加载(没设过的字段 fallback 到全局默认值)。
     */
    data class DeviceParams(
        val tempDrop: Double,
        val humiDrop: Double,
        val tempmax: Double,
        val tempmin: Double,
        val humimax: Double,
        val humimin: Double,
        val humitempDrop: Int,         // 下降报警开关:0/1
        val thresholdBeyond: Int,       // 阈值报警开关:0/1
        val vibrationAlarmEnable: Int, // 震动报警开关:0/1
        val voiceAlarmEnable: Int,     // 蜂鸣报警开关:0/1
        val delayAlarm: Double
    )

    /** 按设备 ID 加载报警参数。优先读 dev_<devId>_<param>,未设置则 fallback 到全局 key,再无则用代码默认值。 */
    private fun loadDeviceParams(devId: String): DeviceParams {
        val ctx = applicationContext
        fun d(param: String, default: String): Double =
            DeviceParamsBook.getOrGlobal(ctx, devId, param, default).toDoubleOrNull() ?: default.toDouble()
        fun flag(param: String, default: String): Int =
            if (DeviceParamsBook.getOrGlobal(ctx, devId, param, default) == "1") 1 else 0
        return DeviceParams(
            tempDrop = d("tempdrop", "2"),
            humiDrop = d("humdrop", "1"),
            tempmax = d("tempmax", "35"),
            tempmin = d("tempmin", "29"),
            humimax = d("hummax", "75"),
            humimin = d("hummin", "40"),
            humitempDrop = flag("dengbeialarm", "1"),
            thresholdBeyond = flag("yuzhialarm", "1"),
            vibrationAlarmEnable = flag("zhendongalarm", "1"),
            voiceAlarmEnable = flag("xianglingalarm", "1"),
            delayAlarm = d("delayalarm", "8")
        )
    }



    private var temp_before15:Double = -50.0
    private var temp_before10:Double = -50.0
    private var temp_before5:Double = -50.0
    private var humi_before15:Double = -50.0
    private var humi_before10:Double = -50.0
    private var humi_before5:Double = -50.0
    //    15、10、5分钟以前的时间的记录，用来判断数据是否过期了
    private var time_before15:Long = 0
    private var time_before10:Long = 0
    private var time_before5:Long = 0
    //    用来判断数据有没有重复
    private var _bkp_temp_time:Long = 0
    private var _bkp_humi_timme:Long = 0
    private var _bkp_all_time:Long = 0
    //    数据过期的标志
    private var _tempOutDate:Int = 0
    private var _humiOutDate:Int = 0

    //温湿度数据下降超过了设定值标志
    private var _tempDropAlarmFlag:Int = 0
    private var _humiDropAlarmFlag:Int = 0
    //    声音和震动报警使能方式
    private var voiceAlarmEnable = 0
    private var vibrationAlarmEnable = 0
    //    参数
    private var _tempDrop:Double = 0.0
    private var _humiDrop:Double = 0.0
    private var _tempmax:Double = 0.0
    private var _tempmin:Double = 0.0
    private var _humimax:Double = 0.0
    private var _humimin:Double = 0.0

    //    温湿度下降报警是否使能
    private var _humitempDrop:Int = 0
    //    超阈值报警是否使能
    private var _thresholdBeyond:Int = 0
    //    延迟
    private var _delayAlarm:Double = 0.0
    private var temp_start_once_flag = true
    private var humi_start_once_flag = true
    private var publish_start_data:String = "0"
    private var time_cali_cnt:Int = 3

    private lateinit var hhandler: Handler
    private lateinit var reConnectTask: Runnable
    private var AlarmEmergent = false
    private lateinit var wakeLock: PowerManager.WakeLock
    private var connectcnt:Int = 0
    private lateinit var bluetoothAdapter: BluetoothAdapter
    /** 未连接 MQTT 时只保留最近一批待转发（有界为 1，AA-005 D-20） */
    private var pendingForwardPayload: String? = null
    /** BLE 读取周期与传感器 3 分钟采样节拍对齐（readme 修改点 3）；手动立即读取通道 wakeReadNow 保留 */
    private val READ_INTERVAL_MS = SensorCadence.SAMPLE_PERIOD_MS
    private val wakeReadNow = Channel<Unit>(Channel.CONFLATED) // 触发“立刻读”的信号（合并最新）

    /** 最近一次协商的 ATT MTU（只用于读取完整性判定与日志） */
    @Volatile private var lastNegotiatedMtu: Int = 23
    /** 本轮连接是否因 MTU 不足而失败 */
    @Volatile private var mtuInsufficient = false

    @Volatile private var writeInFlight = false


//    private val bluetoothAdapter: BluetoothAdapter? = BluetoothAdapter.getDefaultAdapter()
    // 注：GATT 连接目标不再硬编码；唯一来源为 MyPrefs.gateway_ble_addr（迁移默认常量只在
    // GatewayIdentity 中定义一次）。legacy 常量名保留供静态核查排除，不再作为连接路径。
    private val handler = Handler(Looper.getMainLooper())
//    private val executor = Executors.newSingleThreadScheduledExecutor()
    private val bluetoothScope = CoroutineScope(Dispatchers.IO + SupervisorJob())

    private val pendingWriteQueue: java.util.concurrent.ConcurrentLinkedQueue<ByteArray> =
        java.util.concurrent.ConcurrentLinkedQueue()
    override fun onCreate() {
        super.onCreate()
        instanceRef = java.lang.ref.WeakReference(this)
        homeViewModel = HomeViewModel.getInstance(application)
        notificationViewModel = NotificationsViewModel.getInstance(application)

        createNotificationChannel()
        prefs = getSharedPreferences("MyPrefs", Context.MODE_PRIVATE)
        val macAddr  = prefs.getString("mac_addr", "000000000000")

        if (macAddr != null) {
            // 在这里使用 macAddr 数据
            processMacAddr(macAddr)
            device_mac = macAddr
        }

        val applicationContext = getApplicationContext()
        mqttClient = MqttAndroidClient(applicationContext, serverUri, clientId)
        hhandler = Handler(Looper.getMainLooper())

        val tempdropdata = prefs.getString("tempdrop", "2")
        if ((tempdropdata != "")&&(tempdropdata != null)) {
            _tempDrop = tempdropdata.toDouble()
        }
        val humdropdata = prefs.getString("humdrop", "1")
        if ((humdropdata != "")&&(humdropdata != null)) {
            _humiDrop = humdropdata.toDouble()
        }
        val tempmaxdata = prefs.getString("tempmax", "35")
        if ((tempmaxdata != "")&&(tempmaxdata != null)) {
            _tempmax = tempmaxdata.toDouble()
//            temp_before5 = _tempmax - 1
        }
        val tempmindata = prefs.getString("tempmin", "29")
        if ((tempmindata != "")&&(tempmindata != null)) {
            _tempmin = tempmindata.toDouble()
        }
        val hummaxdata = prefs.getString("hummax", "75")
        if ((hummaxdata != "")&&(hummaxdata != null)) {
            _humimax = hummaxdata.toDouble()
//            humi_before5 = _humimax - 1
        }
        val hummindata = prefs.getString("hummin", "40")
        if ((hummindata != "")&&(hummindata != null)) {
            _humimin = hummindata.toDouble()
        }
        val delayalarmdata = prefs.getString("delayalarm", "8")
        if ((delayalarmdata != "")&&(delayalarmdata != null)) {
            _delayAlarm = delayalarmdata.toDouble()
            Log.i("MqttService", "delayalarm=${_delayAlarm}")
        }


        val dengbeialarmflag = prefs.getString("dengbeialarm", "1")
        if ((dengbeialarmflag != "")&&(dengbeialarmflag != null)) {
            if(dengbeialarmflag == '1'.toString()){
                _humitempDrop = 1
            }else {
                _humitempDrop = 0
            }
        }
        val yuzialarmflag = prefs.getString("yuzhialarm", "1")
        if ((yuzialarmflag != "")&&(yuzialarmflag != null)) {
            if(yuzialarmflag == '1'.toString()){
                _thresholdBeyond = 1
            }else {
                _thresholdBeyond = 0
            }
        }
        val zhendongalarmflag = prefs.getString("zhendongalarm", "1")
        if ((zhendongalarmflag != "")&&(zhendongalarmflag != null)) {
            if(zhendongalarmflag == '1'.toString()){
                vibrationAlarmEnable = 1
            }else {
                vibrationAlarmEnable = 0
            }
        }
        val xianglingalarmflag = prefs.getString("xianglingalarm", "1")
        if ((xianglingalarmflag != "")&&(xianglingalarmflag != null)) {
            if(xianglingalarmflag == '1'.toString()){
                voiceAlarmEnable = 1
            }else {
                voiceAlarmEnable = 0
            }
        }

        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "MqttService::WakeLock")
        if (!wakeLock.isHeld) {
            wakeLock.acquire()
        }

        val bluetoothManager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        bluetoothAdapter = bluetoothManager.adapter
        if (macAddr != null) {
            if(!macAddr.startsWith("1010")) {
                startBluetoothTask()
            }
        }
        //startBluetoothTask()

        // 冷启动补传：把待发箱里未完成的读数尝试上传一次（门控在 repository 内；失败不阻塞启动）
        uploadRepository.triggerUpload()
    }

    private fun startBluetoothTask() {
        bluetoothScope.launch {
            while (isActive) {
//                if(connectcnt < 40) {
//                    connectToBluetoothDevice() // 调用挂起函数
//                }
//                connectToBluetoothDevice()
//                delay(5 * 60 * 1000) // 每5分钟延时

                select<Unit> {
                    onTimeout(READ_INTERVAL_MS) { /* 时间到了 */ }
                    wakeReadNow.onReceiveCatching { /* 收到唤醒 */ }
                }
                // 执行至少一次读取；如果在执行期间又来了触发，读完后立刻再来一轮（不等待）
                do {
                    // 每轮 BLE 开始：补传待发箱（网络恢复/上次失败的重试由此推进）
                    uploadRepository.triggerUpload()
                    connectToBluetoothDevice()
                    // 尝试“吃掉”在执行期间累积的触发；只要还有就继续读，不走 delay
                    val more = wakeReadNow.tryReceive().isSuccess
                } while (more)
            }
        }
    }


    private fun hex8ToBytes4(id8: String): ByteArray {
        require(Regex("^[0-9A-Fa-f]{8}$").matches(id8)) { "id must be 8-hex chars" }
        val out = ByteArray(4)
        for (i in 0 until 4) {
            out[i] = id8.substring(i*2, i*2+2).toInt(16).toByte()
        }
        return out
    }

    private fun buildWritePayload(ids: List<String>): ByteArray {
        val cleaned = ids.map { it.trim() }.filter { it.isNotEmpty() }
        require(cleaned.isNotEmpty()) { "no id" }
        val body = cleaned.flatMap { hex8ToBytes4(it).asIterable() }.toByteArray()
        return byteArrayOf(0xA1.toByte(), cleaned.size.toByte()) + body
    }

    fun buildAllSavedIdsA1SinglePacket(
        context: Context,
        maxCount: Int = GatewayReadGuard.MAX_DEVICES
    ): ByteArray? {
        val all = MacIdBook.all(context).map { (id8, _name) -> id8 }.distinct()
        if (all.isEmpty()) return null
        // AA-005 D-31：容量超过 9 台时必须拒绝，不静默截断（否则网关无法完整回传）
        if (all.size > maxCount || all.size > GatewayReadGuard.MAX_DEVICES) {
            Log.w(
                "MqttService",
                "A1 write refused: bound=${all.size} max=$maxCount capacity=${GatewayReadGuard.MAX_DEVICES}"
            )
            return null
        }
        require(all.all { it.length == 8 && it.all { c -> c in "0123456789abcdefABCDEF" } })
        return buildA1Payload4B(all)
    }

    private fun buildA1Payload4B(ids8Hex: List<String>): ByteArray {
        require(ids8Hex.isNotEmpty()) { "ids is empty" }
        require(ids8Hex.size < 256) { "count must fit in 1 byte" }

        val out = ByteArray(1 + 1 + ids8Hex.size * 4)
        var p = 0
        out[p++] = 0xA1.toByte()
        out[p++] = ids8Hex.size.toByte()

        ids8Hex.forEach { hex8 ->
            val s = hex8.uppercase()
            out[p++] = ((hexNib(s[0]) shl 4) or hexNib(s[1])).toByte()
            out[p++] = ((hexNib(s[2]) shl 4) or hexNib(s[3])).toByte()
            out[p++] = ((hexNib(s[4]) shl 4) or hexNib(s[5])).toByte()
            out[p++] = ((hexNib(s[6]) shl 4) or hexNib(s[7])).toByte()
        }
        return out
    }

    private fun hexNib(c: Char): Int = when (c) {
        in '0'..'9' -> c.code - '0'.code
        in 'A'..'F' -> c.code - 'A'.code + 10
        in 'a'..'f' -> c.code - 'a'.code + 10
        else -> error("non-hex char: $c")
    }

    private fun chunkForMtu(payload: ByteArray, mtu: Int): List<ByteArray> {
        val maxChunk = (mtu - 3).coerceAtLeast(20) // 退化保护
        val chunks = mutableListOf<ByteArray>()
        var i = 0
        while (i < payload.size) {
            val end = (i + maxChunk).coerceAtMost(payload.size)
            chunks += payload.copyOfRange(i, end)
            i = end
        }
        return chunks
    }

    private fun ByteArray.toHexSep(colon: Boolean = true): String =
        this.joinToString(if (colon) ":" else "") { "%02X".format(it) }


    private fun u16be(b: ByteArray, i: Int): Int =
        ((b[i].toInt() and 0xFF) shl 8) or (b[i + 1].toInt() and 0xFF)

    private fun s16be(b: ByteArray, i: Int): Int {
        val v = u16be(b, i)
        return if ((v and 0x8000) != 0) v - 0x10000 else v
    }


    /**
     * 解密 BLE 聚合帧并交给 [GatewayFrameCodec] 解码。
     * 帧长不足/无设备/密文未对齐/解密失败一律返回 Rejected，不抛异常、不产生读数。
     * 注：明文中多出的尾部填充（协议栈读满）由 codec 按 devCount 截断，与改动前一致。
     */
    fun decryptAndParseEcbFrame(
        value: ByteArray,
        key16: ByteArray = APP_AES_KEY16
    ): GatewayFrameCodec.Result {
        if (value.isEmpty() || value.size % 16 != 0) {
            return GatewayFrameCodec.Result.Rejected(
                GatewayFrameCodec.RejectionReason.CIPHERTEXT_NOT_ALIGNED,
                "cipher=${value.size}B"
            )
        }
        val plain = try {
            aesEcbDecrypt(value, key16)
        } catch (e: Exception) {
            return GatewayFrameCodec.Result.Rejected(
                GatewayFrameCodec.RejectionReason.DECRYPT_FAILED,
                e.message ?: e.javaClass.simpleName
            )
        }
        return GatewayFrameCodec.decodeAggregatedFrame(plain)
    }

    private fun ByteArray.toHex(sep: String = " ") =
        joinToString(sep) { "%02X".format(it) }

    // 解密（ECB/NoPadding）
    fun aesEcbDecrypt(ciphertext: ByteArray, key16: ByteArray): ByteArray {
        Log.i("MqttService","cipher length = ${ciphertext.size}")
        require(ciphertext.size % 16 == 0) { "cipher length must be 16-byte aligned" }
        val cipher = Cipher.getInstance("AES/ECB/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key16, "AES"))
        return cipher.doFinal(ciphertext)
    }



    fun parseUnencryptedFrame(value: ByteArray): ParsedFrameRaw {
        require(value.size >= 16) { "frame too short" }

        // 头块：gwid6(0..5), devCount(6)
        val gwid6 = value.copyOfRange(0, 6)
        val devCount = value[6].toInt() and 0xFF

        val expected = 16 * (1 + devCount)
        require(value.size >= expected) { "frame length ${value.size} < expected $expected" }

        // 有些栈会把特征固定长度读满，后面是 0；只取前 expected 个字节
        val frame = value.copyOf(expected)

        val gatewayIdHex = gwid6.joinToString(":") { "%02X".format(it) }

        val list = ArrayList<ByteArray>(devCount)
        var off = 16
        repeat(devCount) {
            val block16 = frame.copyOfRange(off, off + 16)
            list += block16.copyOfRange(0, 8) // 前8B为有效载荷
            off += 16
        }

        return ParsedFrameRaw(gatewayIdHex, devCount, list)
    }

    fun interpretPayloadV3(payload8: ByteArray, tempSigned: Boolean = true): DeviceReadingV3 {
        require(payload8.size == 8)

        val devIdBytes = payload8.copyOfRange(0, 4)           // 大端原样保留
        val devIdHex = devIdBytes.toHexSep(true)

        val humRaw = u16be(payload8, 4)                       // 湿度 ×0.1 %RH
        val humidity = humRaw / 10.0

        val tRaw = if (tempSigned) s16be(payload8, 6) else u16be(payload8, 6)
        val temperature = tRaw / 10.0                         // 温度 ×0.1 °C

        return DeviceReadingV3(devIdBytes, devIdHex, humidity, temperature)
    }
    // ---------- 链路状态与权限（AA-005 G-1 / D-19） ----------

    private fun setLinkStatus(status: String, userMessage: String = "") {
        val text = if (userMessage.isBlank()) status else userMessage
        try {
            homeViewModel._linkStatus.postValue(text)
        } catch (e: Exception) {
            Log.w("MqttService", "update link status failed: ${e.message}")
        }
        Log.i("MqttService", "link_state=$status${if (userMessage.isBlank()) "" else " msg=$userMessage"}")
    }

    /**
     * AA-007 A-3：与 [setLinkStatus] 完全一致，只额外把终态记入本周期汇总。
     * 不改变状态映射、不改变 UI 更新、不影响控制流。
     */
    private fun setCycleStatus(cycle: BleCycleTracker, status: String, userMessage: String = "") {
        cycle.onLinkState(status)
        setLinkStatus(status, userMessage)
    }

    private fun grantedPermissions(): Set<PermissionNeed> {
        val granted = mutableSetOf<PermissionNeed>()
        fun has(p: String): Boolean =
            ActivityCompat.checkSelfPermission(this, p) == PackageManager.PERMISSION_GRANTED
        if (has(android.Manifest.permission.BLUETOOTH_CONNECT)) granted += PermissionNeed.BLUETOOTH_CONNECT
        if (has(android.Manifest.permission.BLUETOOTH_SCAN)) granted += PermissionNeed.BLUETOOTH_SCAN
        if (has(android.Manifest.permission.ACCESS_FINE_LOCATION)) granted += PermissionNeed.FINE_LOCATION
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            has(android.Manifest.permission.POST_NOTIFICATIONS)
        ) {
            granted += PermissionNeed.POST_NOTIFICATIONS
        }
        return granted
    }

    private fun adapterEnabledSafely(): Boolean = try {
        bluetoothAdapter.isEnabled
    } catch (e: SecurityException) {
        false
    }

    private fun isLocationEnabled(): Boolean = try {
        val lm = getSystemService(Context.LOCATION_SERVICE) as android.location.LocationManager
        lm.isLocationEnabled
    } catch (e: Exception) {
        false
    }

    private fun evaluatePermission(needScan: Boolean = false): Policy =
        BlePermissionPolicy.evaluate(
            sdkInt = Build.VERSION.SDK_INT,
            granted = grantedPermissions(),
            needScan = needScan,
            adapterEnabled = adapterEnabledSafely(),
            locationEnabled = isLocationEnabled()
        )

    private fun checkBluetoothPermission(): Boolean = evaluatePermission(needScan = false).canConnect

    private fun isBluetoothEnabled(): Boolean = adapterEnabledSafely()

    private fun isBluetoothBusy(): Boolean {
        if (!checkBluetoothPermission()) return false
        val bluetoothManager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val connectedDevices = try {
            bluetoothManager.getConnectedDevices(BluetoothProfile.GATT)
        } catch (e: SecurityException) {
            Log.w("MqttService", "getConnectedDevices denied: ${e.message}")
            return false
        }
        if (connectedDevices.isNotEmpty()) {
            Log.i("MqttService", "Currently connected devices: $connectedDevices")
            return true
        }
        return false
    }

    /** GATT 目标：已保存 gateway_ble_addr；未保存且未清除时用迁移默认；已清除返回 null */
    private fun gatewayBleAddress(): String? = GatewayIdentity.resolveAddress(
        prefs.getString(GatewayIdentity.PREF_GATEWAY_BLE_ADDR, ""),
        prefs.getBoolean(GatewayIdentity.PREF_GATEWAY_BLE_ADDR_CLEARED, false)
    )

    private fun boundDeviceCount(): Int = try {
        MacIdBook.count(applicationContext)
    } catch (e: Exception) {
        0
    }

    /**
     * 一次 BLE 读取周期。
     *
     * AA-007 A-3：周期结束（含早退）输出一行 [BleCycleSummary]，只汇总本周期观测到的
     * attempts/终态/耗时/mtu/valueSize/devCount，不改重试次数、超时、门控或读写流程。
     */
    private suspend fun connectToBluetoothDevice() {
        val cycle = BleCycleTracker()
        try {
            readCycle(cycle)
        } finally {
            BleCycleSummary.emit(cycle.summary())
        }
    }

    private suspend fun readCycle(cycle: BleCycleTracker) {
        val policy = evaluatePermission(needScan = false)
        if (!policy.canConnect) {
            Log.i(
                "MqttService",
                "BLE connect blocked: reason=${policy.reason} sdkInt=${Build.VERSION.SDK_INT} " +
                        "missing=${policy.missing} needScan=false adapterEnabled=${adapterEnabledSafely()}"
            )
            setCycleStatus(cycle, policy.reason.name, policy.userMessage)
            return
        }

        val address = gatewayBleAddress()
        if (address.isNullOrBlank()) {
            Log.i("MqttService", "BLE connect blocked: gateway address cleared/unset")
            setCycleStatus(cycle, "GATEWAY_UNSET", "未配置网关地址（搜索附近网关）")
            return
        }

        val boundCount = boundDeviceCount()
        when (GatewayReadGuard.capacityVerdict(boundCount)) {
            is GatewayReadGuard.Capacity.Exceeded -> {
                Log.i(
                    "MqttService",
                    "BLE read blocked: link_state=BINDING_CAPACITY_EXCEEDED bound=$boundCount " +
                            "max=${GatewayReadGuard.MAX_DEVICES}"
                )
                setCycleStatus(
                    cycle,
                    "BINDING_CAPACITY_EXCEEDED",
                    "已绑定 $boundCount 台设备，超过网关完整传输上限 ${GatewayReadGuard.MAX_DEVICES} 台（请先删除多余设备）"
                )
                return
            }
            GatewayReadGuard.Capacity.Ok -> Unit
        }

        if (isBluetoothBusy()) {
            Log.i("MqttService", "Bluetooth is busy with another connection")
            setCycleStatus(cycle, "CONNECT_FAILED", "蓝牙被其他连接占用（重试）")
            return
        }

        val device = try {
            bluetoothAdapter.getRemoteDevice(address)
        } catch (e: Exception) {
            Log.w("MqttService", "Invalid gateway_ble_addr=$address: ${e.message}")
            setCycleStatus(cycle, "GATEWAY_UNSET", "未配置网关地址（地址无效，请重新选择）")
            return
        }

        Log.i(
            "MqttService",
            "BLE target: gateway_ble_addr=$address (BLE 连接目标), mac_addr=$device_mac (平台身份)"
        )
        setCycleStatus(cycle, "CONNECTING", "正在连接网关…")

        val maxAttempts = 5
        val retryDelay = 2000L
        var attempt = 0
        var connected = false
        var mtuRetried = false
        mtuInsufficient = false

        while (attempt < maxAttempts && !connected) {
            attempt++
            cycle.onAttempt()
            Log.i("MqttService", "Attempt $attempt to connect to Bluetooth device...")
            mtuInsufficient = false

            try {
                withTimeout(18000L) {
                    if (connectAndReadData(device, cycle)) {
                        connected = true
                        Log.i("MqttService", "Successfully connected and read data on attempt $attempt")
                    }
                }
            } catch (e: TimeoutCancellationException) {
                Log.i("MqttService", "Connection attempt $attempt timed out")
            } catch (e: Exception) {
                Log.e("MqttService", "Connection attempt $attempt failed: ${e.message}", e)
            }

            if (!connected && mtuInsufficient) {
                if (!mtuRetried) {
                    mtuRetried = true
                    Log.i(
                        "MqttService",
                        "MTU insufficient (mtu=$lastNegotiatedMtu); retrying connect once"
                    )
                    delay(1000)
                    continue
                }
                Log.i(
                    "MqttService",
                    "link_state=READ_INCOMPLETE reason=MTU_TOO_SMALL mtu=$lastNegotiatedMtu"
                )
                setCycleStatus(
                    cycle,
                    "READ_INCOMPLETE",
                    "读取不完整（MTU=$lastNegotiatedMtu，传输长度不足）"
                )
                break
            }

            if (!connected && attempt < maxAttempts) {
                Log.i("MqttService", "Retrying connection after delay...")
                delay(retryDelay)
            }
        }

        if (!connected && !mtuInsufficient) {
            Log.i("MqttService", "Max attempts reached. Connection failed.")
            setCycleStatus(cycle, "CONNECT_FAILED", "网关连接失败（重试 / 检查网关电源）")
        }
    }

    @SuppressLint("MissingPermission")
    private suspend fun connectAndReadData(device: BluetoothDevice, cycle: BleCycleTracker): Boolean {
        var result = false
        withContext(Dispatchers.IO) {
            var gatt: BluetoothGatt? = null
            val done = CompletableDeferred<Boolean>()
            var closed = false
            var negotiatedMtu = 23



            try {
                val gattCallback = object : BluetoothGattCallback() {
                    override fun onConnectionStateChange(
                        gatt: BluetoothGatt,
                        status: Int,
                        newState: Int
                    ) {
                        if (status != BluetoothGatt.GATT_SUCCESS) {
                            Log.i("MqttService", "Connect error status=$status")
                            done.complete(false);  return
                        }

                        if (newState == BluetoothProfile.STATE_CONNECTED) {


                            Log.i("MqttService", "Connected to device, discovering services...")
                            if (checkBluetoothPermission()) {
//                                gatt.discoverServices()
                                val requested = gatt.requestMtu(240)
                                if (!requested) {
                                    // 请求 MTU 本身失败：按 MTU 不足处理（不发起读，避免截断快文）
                                    mtuInsufficient = true
                                    Log.w(
                                        "MqttService",
                                        "link_state=READ_INCOMPLETE reason=MTU_REQUEST_REJECTED mtu=$lastNegotiatedMtu"
                                    )
                                    if (!done.isCompleted) done.complete(false)
                                    safelyDisconnectAndClose(gatt)
                                }
                            }
                        } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                            if (!done.isCompleted) done.complete(false)
                            Log.i("MqttService", "Disconnected from device")
                        }
                    }
                    override fun onMtuChanged(g: BluetoothGatt, mtu: Int, status: Int) {
                        negotiatedMtu = if (status == BluetoothGatt.GATT_SUCCESS) mtu else 23
                        lastNegotiatedMtu = negotiatedMtu
                        cycle.onMtu(negotiatedMtu)
                        val expectedDevices = boundDeviceCount().coerceAtLeast(1)
                        val required = GatewayReadGuard.expectedFrameSize(expectedDevices) + GatewayReadGuard.ATT_OVERHEAD
                        Log.i(
                            "MqttService",
                            "MTU negotiated: mtu=$negotiatedMtu (status=$status), expectedDevices=$expectedDevices, requiredMtu=$required"
                        )
                        when (val verdict = GatewayReadGuard.mtuVerdict(negotiatedMtu, expectedDevices)) {
                            is GatewayReadGuard.MtuVerdict.Proceed -> g.discoverServices()
                            is GatewayReadGuard.MtuVerdict.Refuse -> {
                                // AA-005 D-32：MTU 不足时不发起读，避免得到截断密文
                                mtuInsufficient = true
                                Log.w(
                                    "MqttService",
                                    "link_state=READ_INCOMPLETE reason=MTU_TOO_SMALL mtu=${verdict.actualMtu} required=${verdict.requiredMtu}"
                                )
                                if (!done.isCompleted) done.complete(false)
                                safelyDisconnectAndClose(g)
                            }
                        }
                    }

                    override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                        if (status == BluetoothGatt.GATT_SUCCESS) {
                            val service =
                                gatt.getService(UUID.fromString("0000ffe0-0000-1000-8000-00805F9B34FB"))
                            if (service != null) {
                                val characteristic =
                                    service.getCharacteristic(UUID.fromString("0000ffe2-0000-1000-8000-00805F9B34FB"))
                                if (characteristic != null && checkBluetoothPermission()) {
                                    gatt.readCharacteristic(characteristic)
                                }
                            }
                        }
                    }

                    override fun onCharacteristicWrite(
                        gatt: BluetoothGatt,
                        characteristic: BluetoothGattCharacteristic,
                        status: Int
                    ) {
                        writeInFlight = false
                        if (status == BluetoothGatt.GATT_SUCCESS) {
                            result = true
                            if (!done.isCompleted) done.complete(true)
                            Log.i("MqttService", "Chunk written OK, left=${pendingWriteQueue.size}")
                        } else {
                            Log.e("MqttService", "Write failed status=$status, left=${pendingWriteQueue.size}")
                            // 失败策略：清空 or 重试；这里简单清空
                            //pendingWriteQueue.clear()
                            Log.e("MqttService", "Write failed status=$status")
                            if (!done.isCompleted) done.complete(false)
                        }
                        // 继续下一块/或收尾
                        //maybeWriteNext(gatt)
                        safelyDisconnectAndClose(gatt)
                    }

                    @Suppress("DEPRECATION")
                    override fun onCharacteristicRead(
                        gatt: BluetoothGatt,
                        characteristic: BluetoothGattCharacteristic,
                        status: Int
                    ) {
                        if (status == BluetoothGatt.GATT_SUCCESS) {
                            val value = characteristic.value
                            val size = value?.size ?: 0
                            cycle.onValueSize(size)
                            // AA-005 D-32：先按实际返回字节数判定完整性，再解密/解码；
                            // 不补零、不拼接跨次快照、不裁掉余字节。
                            if (value == null || size % 16 != 0) {
                                val linkStatus = GatewayReadState.unaligned(size)
                                Log.w(
                                    "MqttService",
                                    "link_state=${linkStatus.code.name} reason=LENGTH_NOT_ALIGNED valueSize=$size"
                                )
                                setCycleStatus(cycle, linkStatus.code.name, linkStatus.text)
                            } else {
                                try {
                                    when (val parsed = decryptAndParseEcbFrame(value)) {
                                        is GatewayFrameCodec.Result.Rejected -> {
                                            // 帧长不足/无设备/密文未对齐/解密失败：明确拒绝，不产生读数；
                                            // 每次拒绝都必须设置终态，不得残留在 CONNECTING（O-AA005-6）
                                            val linkStatus = GatewayReadState.rejected(parsed.reason, parsed.detail)
                                            Log.w(
                                                "MqttService",
                                                "BLE frame rejected: ${parsed.reason} (${parsed.detail}) " +
                                                        "link_state=${linkStatus.code.name}"
                                            )
                                            setCycleStatus(cycle, linkStatus.code.name, linkStatus.text)
                                        }
                                        is GatewayFrameCodec.Result.Success -> {
                                            cycle.onDevCount(parsed.devCount)
                                            when (
                                                val length = GatewayReadGuard.lengthVerdict(size, parsed.devCount)
                                            ) {
                                                is GatewayReadGuard.LengthVerdict.Refuse -> {
                                                    val linkStatus = GatewayReadState.lengthRefused(
                                                        length.reason, length.actualBytes, length.expectedBytes
                                                    )
                                                    Log.w(
                                                        "MqttService",
                                                        "link_state=${linkStatus.code.name} reason=${length.reason} actual=${length.actualBytes} expected=${length.expectedBytes} devCount=${parsed.devCount}"
                                                    )
                                                    setCycleStatus(cycle, linkStatus.code.name, linkStatus.text)
                                                }
                                                is GatewayReadGuard.LengthVerdict.Proceed -> {
                                                    Log.i(
                                                        "MqttService",
                                                        "GwID=${parsed.gatewayIdHex}, dev=${parsed.devCount}, valueSize=$size, mtu=$lastNegotiatedMtu"
                                                    )
                                                    processBleSamples(parsed, size, cycle)
                                                }
                                            }
                                        }
                                    }
                                } catch (e: Exception) {
                                    // AA-007 A-3：解析/处理抛异常也必须给本周期一个可识别终态。
                                    // 只写诊断累加器（不改首页链路条、不改控制流）。
                                    cycle.onLinkState(GatewayReadState.Code.READ_INVALID.name)
                                    Log.e("MqttService", "Decrypt/parse failed: ${e.message}", e)
                                }
                            }

                            val started = maybeWriteNext(gatt)
                            if (!started) {
                                // 没有要写的/写失败：在这里收尾
                                result = true
                                if (!done.isCompleted) done.complete(true)
                                safelyDisconnectAndClose(gatt)
                            }

                            //result = true

//                            Log.i("MqttService", "Humidity List: $humidityList")
//                            Log.i("MqttService", "Temperature List: $temperatureList")
                            //done.complete(true)
                        } else {
                            if (!done.isCompleted) done.complete(false)
                            //done.complete(false)
                            Log.i("MqttService", "Failed to read characteristic")
                        }
//                        if (checkBluetoothPermission()) {
//                            safelyDisconnectAndClose(gatt)
//                        }
                    }
                }

                gatt = device.connectGatt(applicationContext, false, gattCallback)
                withTimeout(16_000) { done.await() }
            } catch (e: Exception) {
                Log.e("MqttService", "Error during connection or data read: ${e.message}", e)
            } finally {
                safelyDisconnectAndClose(gatt)
            }
        }
        return result

    }

    /**
     * 处理一次完整快照：占位块跳过；有效读数按接收时间逐条处理；随后尝试整批转发。
     * 占位不写库/不入队/不建卡片/不报警（AA-005 D-25）。
     *
     * AA-007 A-3：成功（`DATA_OK`）与全占位（`GATEWAY_NO_DATA`）两条终态都必须写入本周期
     * [BleCycleTracker]，否则汇总会停留在 `CONNECTING`（EV-SW-ALM-DIAG-20261202 §5 的实测缺陷）。
     * 本函数在 BLE GATT 回调线程执行，累加器字段为 `@Volatile`，读取协程可见。
     * 除终态记录外，UI 更新、入库、转发与告警行为不变。
     */
    private fun processBleSamples(
        frame: GatewayFrameCodec.Result.Success,
        returnedBytes: Int,
        cycle: BleCycleTracker
    ) {
        val receiveTime = System.currentTimeMillis() / 1000
        val valid = ArrayList<BleObservation.Reading>(frame.devCount)
        var placeholderCount = 0

        frame.samples.forEach { sample ->
            when (val observation = BleObservation.classify(sample)) {
                is BleObservation.Observation.Placeholder -> {
                    placeholderCount++
                    Log.i("MqttService", "gateway placeholder block skipped (dev=${sample.devIdHex})")
                }
                is BleObservation.Observation.Valid -> {
                    val reading = observation.reading
                    valid += reading
                    Log.i(
                        "MqttService",
                        " id=${reading.devId}, H=${BleBatchForwarding.formatX10(reading.hX10)}%, " +
                                "T=${BleBatchForwarding.formatX10(reading.tX10)}°C"
                    )
                    processTemperatureHumidityData(
                        reading.devId, reading.temperatureC, reading.humidityPct, receiveTime
                    )
                }
            }
        }

        if (valid.isEmpty() && frame.devCount > 0) {
            Log.i("MqttService", "link_state=GATEWAY_NO_DATA reason=ALL_PLACEHOLDER")
            val linkStatus = GatewayReadState.success(
                timeLabel = java.text.SimpleDateFormat("HH:mm", java.util.Locale.US)
                    .format(java.util.Date(receiveTime * 1000)),
                devCount = frame.devCount,
                validCount = 0
            )
            setCycleStatus(cycle, linkStatus.code.name, linkStatus.text)
        } else {
            val linkStatus = GatewayReadState.success(
                timeLabel = java.text.SimpleDateFormat("HH:mm", java.util.Locale.US)
                    .format(java.util.Date(receiveTime * 1000)),
                devCount = frame.devCount,
                validCount = valid.size
            )
            setCycleStatus(cycle, linkStatus.code.name, linkStatus.text)
        }

        Log.i(
            "MqttService",
            "BLE batch: gw=${frame.gatewayIdHex} dev=${frame.devCount} valid=${valid.size} " +
                    "placeholder=$placeholderCount valueSize=$returnedBytes mtu=$lastNegotiatedMtu"
        )
        forwardBleBatch(valid, receiveTime, allPlaceholder = valid.isEmpty() && frame.devCount > 0)
    }

    /** 平台身份存在且不以 1010 开头时才由 App 发布 BLE 批次（保持既有 topic 分支） */
    private fun shouldPublishBle(): Boolean =
        device_mac.isNotBlank() && !device_mac.startsWith("1010")

    /**
     * 整批转发：数量/ID/顺序与绑定一致才发布；未连接时只保留最近一批（有界为 1）。
     * 拒绝只影响发布，本地处理已完成（AA-005 D-20）。
     */
    private fun forwardBleBatch(
        readings: List<BleObservation.Reading>,
        timeSeconds: Long,
        allPlaceholder: Boolean
    ) {
        if (!shouldPublishBle()) return
        val boundOrder = try {
            MacIdBook.all(applicationContext).map { it.first }
        } catch (e: Exception) {
            Log.w("MqttService", "load bound order failed: ${e.message}")
            emptyList()
        }
        when (val plan = BleBatchForwarding.plan(readings, boundOrder, timeSeconds, allPlaceholder)) {
            is BleBatchForwarding.Plan.Forward -> {
                if (mqttClient.isConnected) {
                    publishMessage(plan.payload, rtopic0)
                } else {
                    pendingForwardPayload = plan.payload
                    Log.i("MqttService", "MQTT offline: keep latest BLE batch (bounded=1)")
                }
            }
            is BleBatchForwarding.Plan.Refuse -> Log.w(
                "MqttService",
                "BLE batch forwarding refused: ${plan.reason} (local processing unaffected)"
            )
        }
    }

    @RequiresPermission(value = "android.permission.BLUETOOTH_CONNECT")
    private fun safelyDisconnectAndClose(gatt: BluetoothGatt?) {
        try {
            gatt?.disconnect()
            gatt?.close()
        } catch (e: Exception) {
            Log.e("MqttService", "Error while closing BluetoothGatt: ${e.message}", e)
        }
    }


    // 注：旧的小端 HEX 字符串解析入口已移除（其 humidity|temperature 小端解释与 IC-002 §4 冲突）；
    // BLE 聚合帧解析统一由 protocol/GatewayFrameCodec 提供。

    // 处理温度湿度数据,包括报警逻辑。每个设备独立调用。
    // devId 必须是 8 位 HEX 大写无分隔(与 MacIdBook 一致)。
    // timeOverride: MQTT 路径用 payload 里的时间(网关上报时间),BLE 路径不传(用系统时间)。
    // skipCloudUpload: 默认 false；仅 atest 受控读数入口传 true，避免测试值写入既有服务。
    //                  只跳过云上传入队，判定/副作用/落库/UI/守护门控与生产调用点完全一致。
    fun processTemperatureHumidityData(
        devId: String,
        temperature: Double,
        humidity: Double,
        timeOverride: Long? = null,
        skipCloudUpload: Boolean = false
    ) {
        try {
            val currentTime = timeOverride ?: (System.currentTimeMillis() / 1000) // Unix 秒

            // 每设备独立报警参数(未设置的字段 fallback 到 DashboardFragment 全局默认值)
            val params = loadDeviceParams(devId)

            // 下降判定基准来自本地库(AA-002 D-05:进程重启后仍可判定);
            // 取 [now-45min, now] 的样本交给 AlarmEvaluator,由它按 5/10/15 分钟时间窗各取最新合格样本。
            val baselines = loadBaselineSamples(devId, currentTime)
            // 无参照点(时间窗内没有任何历史样本)时清掉该设备的 sparkline(沿用旧“无参照点则清屏”语义)
            if (baselines.isEmpty()) {
                try {
                    homeViewModel.clearDevice(devId)
                } catch (e: Exception) {
                    Log.w("DataProcessor", "clearDevice failed: ${e.message}")
                }
            }

            // 报警判定(纯逻辑模块:时间窗下降 + 阈值超限 + 紧急 >65.0℃,文案/优先级与改动前一致)
            val verdict = AlarmEvaluator.evaluate(
                now = currentTime,
                temperature = temperature,
                humidity = humidity,
                parameters = AlarmEvaluator.Parameters(
                    tempDrop = params.tempDrop,
                    humiDrop = params.humiDrop,
                    tempMax = params.tempmax,
                    tempMin = params.tempmin,
                    humiMax = params.humimax,
                    humiMin = params.humimin,
                    dropEnabled = params.humitempDrop == 1,
                    thresholdEnabled = params.thresholdBeyond == 1
                ),
                history = baselines
            )

            val alarmMessage = verdict.message
            val alarmSeverity = verdict.severity.toAppSeverity()

            // 震动/铃声开关:仅下降/超限走普通 episode 通道;紧急报警在下方直接触发(不受其限制)
            val ordinaryAlarm = verdict.outcome == AlarmEvaluator.Outcome.DROP ||
                    verdict.outcome == AlarmEvaluator.Outcome.THRESHOLD
            val vibrateWanted = ordinaryAlarm && params.vibrationAlarmEnable == 1
            val ringWanted = ordinaryAlarm && params.voiceAlarmEnable == 1

            // AA-007 A-2/D-44..D-46：普通报警用 episode 去重（同 key 只副作用一次，900 s 仅为
            // 新 episode 的最小间隔）；守护开关只影响是否放行副作用，不影响 episode 记录。
            // 紧急报警不进入本判定，仍由下方独立路径每次提醒。
            if (verdict.outcome != AlarmEvaluator.Outcome.EMERGENCY) {
                try {
                    handleAlarmEpisode(
                        devId = devId,
                        outcome = verdict.outcome,
                        temperature = temperature,
                        humidity = humidity,
                        guardOn = homeViewModel.startData.value == 1,
                        vibrateWanted = vibrateWanted,
                        ringWanted = ringWanted
                    )
                } catch (e: Exception) {
                    Log.w("DataProcessor", "alarm episode handling failed: ${e.message}")
                }
            }

            // 紧急报警(温度超过 65 度,火灾预警):每次都通知,不受 900 秒节流限制。
            // 本块整体独立保护:震动/铃声/通知任一失败都不得跳过入库与上传触发(步骤隔离)。
            AlarmEmergent = verdict.outcome == AlarmEvaluator.Outcome.EMERGENCY
            if (AlarmEmergent) {
                try {
                    VibrationPlayer.vibratePhone(this@MqtttService, 300 * 1000, true)
                    RingtonePlayer.startAlarm(this@MqtttService)
                    val emergentDeviceName = MacIdBook.all(applicationContext).find { it.first == devId }?.second ?: devId
                    sendAlarmNotification(devId, emergentDeviceName, alarmMessage, alarmSeverity)
                } catch (e: Exception) {
                    Log.w("DataProcessor", "emergency alert side effects failed: ${e.message}")
                }
            }

            // 推送给 UI(更新 _devices Map,卡片墙 observe);独立保护
            try {
                homeViewModel.updateDeviceAlarm(devId, alarmMessage, alarmSeverity)
            } catch (e: Exception) {
                Log.w("DataProcessor", "updateDeviceAlarm failed: ${e.message}")
            }

            // 报警事件落库(只记 WARNING/ALARM,NORMAL 不记);独立保护:落库失败不影响入库/上传
            try {
                when (alarmMessage) {
                    "温度湿度下降报警" -> storeAlarmEvent(
                        this@MqtttService, devId,
                        TemperatureDatabaseHelper.ALARM_TYPE_DROP, alarmMessage, currentTime
                    )
                    "温湿度超限报警" -> storeAlarmEvent(
                        this@MqtttService, devId,
                        TemperatureDatabaseHelper.ALARM_TYPE_THRESHOLD, alarmMessage, currentTime
                    )
                    "紧急报警，温度超过65度，谨防火灾" -> storeAlarmEvent(
                        this@MqtttService, devId,
                        TemperatureDatabaseHelper.ALARM_TYPE_EMERGENCY, alarmMessage, currentTime
                    )
                }
            } catch (e: Exception) {
                Log.w("DataProcessor", "storeAlarmEvent failed: ${e.message}")
            }

            // 存储逻辑:单条读数 + 真实采样时间(BLE=接收时刻 / MQTT=payload 首段);守护关闭时不写入。
            // 入库与上传触发各自独立保护:任一步失败不得影响其它步骤。
            val humistartflag = homeViewModel.startData.value
            if (humistartflag != null) {
                try {
                    storeTemperatureReading(
                        this@MqtttService,
                        devId,
                        currentTime,
                        temperature,
                        humidity,
                        humistartflag
                    )
                } catch (e: Exception) {
                    Log.e("DataProcessor", "storeTemperatureReading failed: ${e.message}")
                }
                // 入库成功后触发云上传:入队按 (dev_id, time) 幂等,门控/退避/独立作用域在 repository 内
                // AA-007 A-4/D-55: 仅 atest 注入读数跳过上传；BLE/MQTT 生产调用点沿用默认 false。
                if (humistartflag == 1 && !skipCloudUpload) {
                    try {
                        uploadRepository.enqueueAndUpload(devId, currentTime, temperature, humidity)
                    } catch (e: Exception) {
                        Log.w("DataProcessor", "enqueue upload failed: ${e.message}")
                    }
                }
            }

            // 显示逻辑:推送给新的 _devices Map;独立保护
            val deviceName = MacIdBook.all(applicationContext).find { it.first == devId }?.second ?: ""
            try {
                homeViewModel.updateDeviceReading(devId, deviceName, temperature, humidity, currentTime)
            } catch (e: Exception) {
                Log.w("DataProcessor", "updateDeviceReading failed: ${e.message}")
            }

            _bkp_all_time = currentTime

        } catch (e: Exception) {
            Log.e("DataProcessor", "Error processing data", e)
        }
    }

    /**
     * 普通报警 episode 判定 + 副作用 + 持久化（AA-007 A-2）。
     *
     * 在 [alarmEpisodeLock] 内完成“读状态→判定→副作用→写状态”，BLE/MQTT 并发回调不会对同一
     * episode 双触发。紧急报警不调用本方法（由调用方独立处理，且不更新普通 lastSideEffectAt）。
     * 震动/响铃开关均为 0 时只记录 episode、不产生副作用、不消耗 episode。
     */
    private fun handleAlarmEpisode(
        devId: String,
        outcome: AlarmEvaluator.Outcome,
        temperature: Double,
        humidity: Double,
        guardOn: Boolean,
        vibrateWanted: Boolean,
        ringWanted: Boolean
    ) {
        synchronized(alarmEpisodeLock) {
            val nowMs = System.currentTimeMillis()
            val previous = AlarmEpisodeStore.load(applicationContext, devId, nowMs)
            val decision = AlarmEpisodeTracker.onEvaluation(
                state = previous,
                outcome = outcome,
                temperatureX10 = AlarmEpisodeTracker.quantizeX10(temperature),
                humidityX10 = AlarmEpisodeTracker.quantizeX10(humidity),
                nowMs = nowMs,
                guardOn = guardOn
            )

            var persisted = decision.nextState
            var fired = false
            var suppressed: String? = null

            if (decision.fireSideEffect) {
                if (!vibrateWanted && !ringWanted) {
                    // 开关全 0：不产生副作用，也不调用 onSideEffectFired（保留待触发资格）。
                    suppressed = "switches_off"
                } else {
                    fired = true
                    val deviceName = MacIdBook.all(applicationContext)
                        .find { it.first == devId }?.second ?: devId
                    try {
                        if (vibrateWanted) {
                            VibrationPlayer.vibratePhone(this@MqtttService, 300 * 1000, true)
                        }
                        if (ringWanted) {
                            RingtonePlayer.startAlarm(this@MqtttService)
                        }
                        sendAlarmNotification(devId, deviceName, decisionReasonMessage(outcome), ordinarySeverity())
                    } catch (e: Exception) {
                        Log.w("DataProcessor", "episode alert side effects failed: ${e.message}")
                    }
                    persisted = AlarmEpisodeTracker.onSideEffectFired(persisted, nowMs)
                }
            }

            AlarmEpisodeStore.save(applicationContext, devId, persisted)

            Log.i(
                "AlarmEpisode",
                "alarm_episode dev=$devId key=${persisted.episodeKey ?: "-"} reason=${decision.reason}" +
                        " lastSideEffectAt=${persisted.lastSideEffectAt} guardOn=$guardOn" +
                        " fire=${decision.fireSideEffect} fired=$fired" +
                        (suppressed?.let { " suppressed=$it" } ?: "")
            )
        }
    }

    /** 普通报警的通知文案（与 [AlarmEvaluator] 的既有文案一致，不新增文案） */
    private fun decisionReasonMessage(outcome: AlarmEvaluator.Outcome): String = when (outcome) {
        AlarmEvaluator.Outcome.DROP -> AlarmEvaluator.MSG_DROP
        AlarmEvaluator.Outcome.THRESHOLD -> AlarmEvaluator.MSG_THRESHOLD
        else -> AlarmEvaluator.MSG_NONE
    }

    /** 普通下降/超限沿用既有 WARNING 级别 */
    private fun ordinarySeverity(): Severity = Severity.WARNING

    /**
     * 取告警判定的时间窗基准样本（AA-002 D-05：基准来自本地库，进程重启后仍可判定）。
     * 范围 = `[now - 15min - 回溯容差, now]`（覆盖 5/10/15 三个窗口的上界）。
     * 查询失败时返回空列表（视为无基准，不报警、不伪造数据）。
     */
    private fun loadBaselineSamples(devId: String, now: Long): List<AlarmEvaluator.Sample> {
        val widestWindow = AlarmEvaluator.DROP_WINDOW_MINUTES.maxOrNull() ?: 15
        val from = now - widestWindow * 60L - AlarmEvaluator.DEFAULT_LOOKBACK_SLACK_SECONDS
        return try {
            DatabaseHelperInstance.getDatabaseHelper(applicationContext)
                .getSamplesInRange(devId, from, now)
                .map { AlarmEvaluator.Sample(it.timestamp, it.temperature, it.humidity) }
        } catch (e: Exception) {
            Log.w("DataProcessor", "baseline query failed: ${e.message}")
            emptyList()
        }
    }

    /** 判定级别 → 应用级别（枚举值同名，仅做类型映射） */
    private fun AlarmEvaluator.Severity.toAppSeverity(): Severity = when (this) {
        AlarmEvaluator.Severity.NORMAL -> Severity.NORMAL
        AlarmEvaluator.Severity.WARNING -> Severity.WARNING
        AlarmEvaluator.Severity.ALARM -> Severity.ALARM
    }

    private fun processMacAddr(macAddr: String) {
        // 处理 macAddr 数据
        // 更新 topic
        rtopic0 = "/$macAddr/a/r0" // 修改 topic 的值
        rtopic1 = "/$macAddr/a/r1"
        stopic0 = "/$macAddr/a/s0"
    }


    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = createNotification()
        startForeground(NOTIFICATION_ID, notification)

        // AA-007 A-1 / D-41：服务收到“停止守护”intent 时再次取消当前铃声与震动（幂等）。
        // 覆盖非 UI 来源的停止；不改下面的 publish_start_data / time_cali_cnt 语义。
        if (intent?.action == "START_STOP_GUARD" && intent.getStringExtra("guardaction") == "0.0") {
            AlarmSilencer.silence(this, "service_guard_stop")
        }

        serviceScope.launch {
            val action = intent?.action
//            connectToBroker()
            if (action == "PUBLISH_DATA") {
                val tempdropdata = intent.getStringExtra("tempdrop")
                val humdropdata = intent.getStringExtra("humdrop")
                val tempmaxdata = intent.getStringExtra("tempmax")
                val tempmindata = intent.getStringExtra("tempmin")
                val hummaxdata = intent.getStringExtra("hummax")
                val hummindata = intent.getStringExtra("hummin")
                val guardtimedata = intent.getStringExtra("guardtime")
                val delayalarmdata = intent.getStringExtra("delayalarm")
                val dengbeialarmdata = intent.getStringExtra("dengbeialarm")
                val yuzhialarmdata = intent.getStringExtra("yuzhialarm")


                if (tempdropdata != null && humdropdata != null && tempmaxdata != null
                    && tempmindata != null && hummaxdata != null && hummindata != null && guardtimedata != null
                    && delayalarmdata != null && dengbeialarmdata != null && yuzhialarmdata != null
                ) {
                    val payload = "$tempdropdata,$humdropdata,$tempmaxdata," +
                            "$tempmindata,$hummaxdata,$hummindata,$guardtimedata,$delayalarmdata,$dengbeialarmdata,$yuzhialarmdata"
                    publishMessage(payload, stopic0)
                }
            }

            if(action == "START_STOP_GUARD"){
                val ga = intent.getStringExtra("guardaction")
                publish_start_data = "$ga"
                time_cali_cnt = 3
                // AA-007 A-2/D-45：显式启动/停止守护是一次会话边界，清除 episode key/alarmed，
                // 保留 lastSideEffectAt（900 s floor 继续生效）。
                AlarmEpisodeStore.clearEpisodes(applicationContext)
            }

            if (action == "RETRY_UPLOAD") {
                // 用户手动重试：清除阻塞状态、恢复被暂停的待发行并立即上传一次（AA-005 D-27）
                uploadRepository.retryBlockedNow()
            }

            if (action == "GATEWAY_CHANGED") {
                // 连接身份变更：立刻触发下一轮读取（不等待 180 s 节拍）
                wakeReadNow.trySend(Unit)
            }

            if (action == "BLE_ENQUEUE_WRITE_IDS") {
                val list = intent.getStringArrayListExtra("ids") ?: arrayListOf()
                val single = intent.getStringExtra("id")
                val ids = (list + listOfNotNull(single)).distinct()

                if (ids.isNotEmpty()) {
                    try {
                        // AA-005 D-31：超过 9 台的写入请求直接拒绝，不截断
                        if (ids.size > GatewayReadGuard.MAX_DEVICES) {
                            Log.w(
                                "MqttService",
                                "BLE_ENQUEUE_WRITE_IDS refused: size=${ids.size} max=${GatewayReadGuard.MAX_DEVICES}"
                            )
                            setLinkStatus(
                                "BINDING_CAPACITY_EXCEEDED",
                                "已绑定 ${ids.size} 台设备，超过网关完整传输上限 ${GatewayReadGuard.MAX_DEVICES} 台"
                            )
                            return@launch
                        }
                        val payload = buildWritePayload(ids)
                        // 先不立刻写；只入队，等待本轮 read 完成后触发
                        val chunks = chunkForMtu(payload, 240)
                        chunks.forEach { pendingWriteQueue.offer(it) }
                        wakeReadNow.trySend(Unit)
                        Log.i(
                            "MqttService",
                            "Enqueued ${chunks.size} chunk(s) for ${ids.size} id(s)"
                        )
                    } catch (e: Exception) {
                        Log.e("MqttService", "enqueue ids failed: ${e.message}", e)
                    }
                }
            }

        }
        scheduleReconnect()

        return START_STICKY
    }


    private fun handlePublishDataAction() {


    }
    @RequiresPermission(android.Manifest.permission.BLUETOOTH_CONNECT)
    private fun maybeWriteNext(gatt: BluetoothGatt?): Boolean {
        if (gatt == null) return false
        val service = gatt.getService(GW_SERVICE_UUID) ?: return false
        val writeChar = service.getCharacteristic(GW_WRITE_UUID) ?: return false

        val payload = buildAllSavedIdsA1SinglePacket(applicationContext) ?: run {
            Log.i("MqttService", "No ids to write (or capacity exceeded)")
            return false // 没有要写的/超出容量
        }

        // 选择写入类型
        val props = writeChar.properties
        val supportsWrite = (props and BluetoothGattCharacteristic.PROPERTY_WRITE) != 0
        val supportsWnr   = (props and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0
        if (!supportsWrite && !supportsWnr) {
            Log.e("MqttService", "Write not permitted")
            return false
        }
        writeChar.writeType = if (supportsWrite)
            BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
        else
            BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE

        // 发送（API 33 区分新旧）
        writeInFlight = true
        val ok = if (Build.VERSION.SDK_INT >= 33) {
            val code = gatt.writeCharacteristic(writeChar, payload, writeChar.writeType)
            Log.i("MqttService", "writeCharacteristic(API33+) code=$code, bytes=${payload.size}")
            code == android.bluetooth.BluetoothStatusCodes.SUCCESS
        } else {
            @Suppress("DEPRECATION")
            run {
                writeChar.value = payload
                val okLegacy = gatt.writeCharacteristic(writeChar)
                Log.i("MqttService", "writeCharacteristic(legacy) ok=$okLegacy, bytes=${payload.size}")
                okLegacy
            }
        }
        if (!ok) {
            writeInFlight = false
            return false
        }

        // 无响应写：不会有回调，我们自己延时收尾
        if (writeChar.writeType == BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE) {
            serviceScope.launch {
                delay(20) // 给底层一点时间
                writeInFlight = false
                safelyDisconnectAndClose(gatt)
                // 如果你想把 connectAndReadData 的 done 也放到这里：done.complete(true)
            }
        }
        return true
    }


    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val serviceChannel = NotificationChannel(
                CHANNEL_ID,
                "MQTT Service Channel",
                NotificationManager.IMPORTANCE_DEFAULT
            )
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(serviceChannel)

            // 早起报告 channel(Phase 3 加)
            val reportChannel = NotificationChannel(
                "daily_report_channel",
                "早起报告",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "每日早上的数据汇总报告"
            }
            manager.createNotificationChannel(reportChannel)

            // 报警 channel(多设备支持:告诉用户是哪个设备在报警)
            val alarmChannel = NotificationChannel(
                "alarm_channel",
                "设备报警",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "温湿度超限/下降/紧急报警"
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 500, 200, 500)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            }
            manager.createNotificationChannel(alarmChannel)
        }
    }

    /**
     * 发送一条系统通知,告诉用户是哪个设备在报警。
     * 用 devId 的 hashcode 做 notificationId,保证不同设备不互相覆盖,但同设备多次报警会更新同一条。
     *
     * AA-007 A-3（D6-b）：投递前后审计，不再存在“通知不可用即静默 return”的无日志路径。
     * 用户可见行为与改动前一致：是否 `notify()` 仍只由 `areNotificationsEnabled()` 决定；
     * 渠道/权限状态只记录，不降级、不绕过系统限制、不修改渠道配置。
     */
    private fun sendAlarmNotification(
        devId: String,
        deviceName: String,
        alarmMessage: String,
        severity: com.jinyuni.dengbei_care.Severity
    ) {
        val ctx = this@MqtttService
        val nm = NotificationManagerCompat.from(ctx)
        val notifyId = devId.hashCode()
        val audit = NotificationAudit.capture(ctx, nm)
        NotificationAudit.logPreflight(devId, notifyId, audit)
        if (!audit.notifyAllowed) {
            // 与改动前相同：通知总开关关闭时不发通知；区别只是不静默，留下原因与可观测状态
            NotificationAudit.logSkip(devId, notifyId, audit)
            return
        }

        val title = if (deviceName.isNotBlank()) {
            "[$deviceName] 报警"
        } else {
            "[$devId] 报警"
        }

        // 点击通知打开 MainActivity(卡片墙),用户能看到红卡片
        val launchIntent = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            ctx,
            devId.hashCode(),
            launchIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val colorRes = when (severity) {
            com.jinyuni.dengbei_care.Severity.ALARM -> com.jinyuni.dengbei_care.R.color.brand_error
            com.jinyuni.dengbei_care.Severity.WARNING -> com.jinyuni.dengbei_care.R.color.brand_warning
            else -> com.jinyuni.dengbei_care.R.color.brand_primary
        }

        val notification = NotificationCompat.Builder(ctx, "alarm_channel")
            .setSmallIcon(com.jinyuni.dengbei_care.R.drawable.ic_launcher_foreground)
            .setContentTitle(title)
            .setContentText(alarmMessage)
            .setStyle(NotificationCompat.BigTextStyle().bigText("$alarmMessage\n设备: $deviceName"))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setColor(ctx.getColor(colorRes))
            .setColorized(true)
            .setContentIntent(pendingIntent)
            .setAutoCancel(true)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .build()

        val activeBefore = NotificationAudit.active(nm, notifyId)
        try {
            nm.notify(devId.hashCode(), notification)
        } catch (e: Exception) {
            Log.w("AlarmNotify", "Failed to post alarm notification", e)
            NotificationAudit.logError(devId, notifyId, audit, e)
            return
        }
        // 立即回读一次：系统是否已持有本 id
        NotificationAudit.logPosted(
            devId, notifyId, audit, "immediate", activeBefore, NotificationAudit.active(nm, notifyId)
        )
        // 再回读一次：部分 ROM 异步登记通知，延迟复读用于区分“App 未投递”与“系统登记/过滤”
        try {
            serviceScope.launch {
                delay(800)
                NotificationAudit.logPosted(
                    devId, notifyId, audit, "delayed_800ms", activeBefore, NotificationAudit.active(nm, notifyId)
                )
            }
        } catch (e: Exception) {
            Log.w(NotificationAudit.TAG, "delayed active check failed: ${e.javaClass.simpleName}")
        }
    }

    private fun createNotification(): Notification {
        val notificationIntent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            notificationIntent,
            PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("MQTT Service")
            .setContentText("Running...")
            .setContentIntent(pendingIntent)
            .build()
    }
    private suspend fun disconnectFromBroker() {
        withContext(Dispatchers.IO) {
            try {

                mqttClient.close()
                // 您可能还需要在这里执行其他与资源释放相关的操作
                Log.d("MqttService", "Disconnected from broker and resources released")
            } catch (e: MqttException) {
                Log.e("MqttService", "Error disconnecting or closing", e)
            }
        }
    }


    private suspend fun connectToBroker() {
        // 将原 MainActivity 中的 connectToBroker 逻辑移到这里
        withContext(Dispatchers.IO) {
            val options = setupSSL()
//            options.keepAliveInterval = 5
//            options.isAutomaticReconnect = true
            options.connectionTimeout = 30

            try {
                val token: IMqttToken = mqttClient.connect(options)

                token.actionCallback = object : IMqttActionListener {
                    override fun onSuccess(asyncActionToken: IMqttToken) {
                        // 连接成功
                        Log.d("MqttService", "Connected to broker")

                        // 网络恢复：触发一次待发箱补传（不阻塞连接回调）
                        uploadRepository.triggerUpload()

                        if (shouldPublishBle()) {
                            // 未连接时只保留最近一批（有界为 1）；连接成功后发布一次
                            pendingForwardPayload?.let { payload ->
                                pendingForwardPayload = null
                                publishMessage(payload, rtopic0)
                            }
                        } else {
                            subscribeToTopic(rtopic0)
                        }
                        connectcnt = 0
//                        subscribeToTopic(rtopic1)
                    }

                    override fun onFailure(asyncActionToken: IMqttToken, exception: Throwable) {
                        // 连接失败
                        Log.e("MqttService", "Failed to connect to broker", exception)
                        notificationViewModel._mqtt_broker_state.value = "网关：断网"
                        connectcnt++
//                        scheduleReconnect()
                    }
                }
            } catch (e: MqttException) {
                Log.e("MqttService", "MQTT connection exception", e)
                notificationViewModel._mqtt_broker_state.value = "网关：断网"
            }
        }
    }

    private fun setupSSL(): MqttConnectOptions {
        val options = MqttConnectOptions()

        try {
            val assetManager = assets
            assetManager.open("jd-ca.crt").use {
                val certificateFactory = CertificateFactory.getInstance("X.509")
                val certificate = certificateFactory.generateCertificate(it)
                val trustStore = KeyStore.getInstance(KeyStore.getDefaultType())
                trustStore.load(null, null)
                trustStore.setCertificateEntry("ca", certificate)

                val trustManagerFactory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm())
                trustManagerFactory.init(trustStore)

                val sslContext = SSLContext.getInstance("TLSv1.2")
                sslContext.init(null, trustManagerFactory.trustManagers, null)
                options.socketFactory = sslContext.socketFactory
                val prefs = getSharedPreferences("MyPrefs", Context.MODE_PRIVATE)
                val savedInput = prefs.getString("mac_addr", "000000000000")
                Log.i("MqttService", "Saved MAC address: $savedInput")
                if ((savedInput != null)&&(savedInput != "")) {
                    options.userName = savedInput
                    options.password = (savedInput + "&^!A:z?").toCharArray()
                }else{
                    options.userName = ""
                    options.password = "".toCharArray()
                }
//                options.isAutomaticReconnect = true
//                options.setAutomaticReconnect(true);
                options.keepAliveInterval = 20
            }


        } catch (e: Exception) {
            Log.e("MqttService", "SSL setup failed", e)
        }

        return options
    }

    private fun subscribeToTopic(topic: String) {
        try {
            mqttClient.subscribe(topic, 1, null, object : IMqttActionListener {
                override fun onSuccess(asyncActionToken: IMqttToken) {
                    Log.d("MqttService", "Subscribed to $topic")
                    notificationViewModel._mqtt_broker_state.value = "网关：已联网"
                }

                override fun onFailure(asyncActionToken: IMqttToken, exception: Throwable) {
                    Log.e("MqttService", "Failed to subscribe to $topic", exception)
                    notificationViewModel._mqtt_broker_state.value = "网关：断网"
                }
            })

            mqttClient.setCallback(object : MqttCallback {
                override fun connectionLost(cause: Throwable) {
                    Log.d("MqttService", "Connection lost")
                    mqttClient.unregisterResources()
//                    scheduleReconnect()
                }

                override fun messageArrived(topic: String, message: MqttMessage) {
                    Log.d("MqttService", "Message received: ${String(message.payload)},${topic}")

//                    homeViewModel._mqttData.value = String(message.payload)
//                    homeViewModel._mqttTopic.value = topic

//                    homeViewModel._mqttData.value = String(message.payload)+":"+topic
                    val temppayload: String = String(message.payload)
                    val temptopic: String = topic

                    readbacktopic = temptopic
                    val device_nu = isSecondSlashFollowedByA(readbacktopic)
                    if (device_nu == 'a') {
                        // MQTT 批量载荷严格归因（payload 不带 devId，只能按 MacIdBook.all() 顺序映射，
                        // 与写入网关 0xA1 配置包的顺序同源）。设备数/温度数/湿度数不一致，或任一为空/
                        // 含非法数值/时间非法 → 拒绝整批（不落库、不上传、不报警）；成功时 devId 随读数下沉。
                        val savedIds = MacIdBook.all(applicationContext).map { it.first }
                        when (val attributed = ReadingAttribution.attribute(temppayload, savedIds)) {
                            is ReadingAttribution.Result.Rejected -> {
                                Log.w(
                                    "MqttService",
                                    "MQTT batch rejected: ${attributed.reason} (${attributed.detail})"
                                )
                            }
                            is ReadingAttribution.Result.Success -> {
                                val batch = attributed.batch
                                if (_bkp_temp_time != batch.timeSeconds) {
                                    _bkp_temp_time = batch.timeSeconds
                                    batch.readings.forEach { r ->
                                        processTemperatureHumidityData(
                                            r.devId, r.temperature, r.humidity, batch.timeSeconds
                                        )
                                    }
                                }
                            }
                        }
                    }


                    time_cali_cnt++
                    if (time_cali_cnt >= 1) {
                        val currtime = System.currentTimeMillis()
                        val payload =
                            publish_start_data + ",$currtime,3.1,3.1,3.1,3.1,3.1,3.1,1,1"
                        publishMessage(payload, stopic0)
//                        if_publish_data = false
                        time_cali_cnt = 0
                        Log.i("MqttService","publish finished")
                    }

                }

                override fun deliveryComplete(token: IMqttDeliveryToken) {
                    Log.d("MqttService", "Message delivered")
                }
            })
        } catch (e: MqttException) {
            Log.e("MqttService", "Subscription failed", e)
        }
    }

    private fun isSecondSlashFollowedByA(input: String): Char? {
        // 找到第一个 '/' 的位置
        val firstSlashIndex = input.indexOf('/')
        if (firstSlashIndex == -1) return 'x' // 如果没有找到 '/'，返回 false

        // 找到第二个 '/' 的位置
        val secondSlashIndex = input.indexOf('/', startIndex = firstSlashIndex + 1)
        if (secondSlashIndex == -1) return 'x' // 如果没有找到第二个 '/'，返回 false

        // 检查第二个 '/' 后面的字符是否是 'a'
        return input.getOrNull(secondSlashIndex + 1)
    }

    private fun isThirdSlashFollowedByA(input: String): Char? {
        // 找到第一个 '/' 的位置
        val firstSlashIndex = input.indexOf('/')
        if (firstSlashIndex == -1) return 'x' // 如果没有找到 '/'，返回 false

        // 找到第二个 '/' 的位置
        val secondSlashIndex = input.indexOf('/', startIndex = firstSlashIndex + 1)
        if (secondSlashIndex == -1) return 'x' // 如果没有找到第二个 '/'，返回 false

        val thirdSlashIndex = input.indexOf('/', startIndex = secondSlashIndex + 1)
        if (thirdSlashIndex == -1) return 'x' // 如果没有找到第二个 '/'，返回 false

        // 检查第二个 '/' 后面的字符是否是 'a'
        return input.getOrNull(thirdSlashIndex + 2)
    }

    fun publishMessage(payload: String, topic: String) {
        if (mqttClient.isConnected) {
            val message = MqttMessage()
            message.payload = payload.toByteArray()
            message.qos = 1

            try {
                mqttClient.publish(topic, message)
            } catch (e: MqttException) {
                Log.e("MqttService", "Failed to publish message", e)
            }
        }else{
            Log.e("MqttService", "not connect ,Failed to publish message")
        }
    }

    private fun scheduleReconnect() {
        serviceScope.launch {
            while(isActive) {
                delay(reconnectInterval)
                if (!mqttClient.isConnected) {

                    Log.d("MqttService", "Attempting to reconnect to broker")
                    try {
                        connectToBroker()
                    } finally {

                    }
                }
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        /** 运行中的服务弱引用。只读访问器，供 atest 受控读数入口确认服务在线。 */
        @Volatile
        private var instanceRef: java.lang.ref.WeakReference<MqtttService>? = null

        /**
         * 只读访问器（AA-007 A-4）：返回当前进程内仍在运行的服务实例，否则 null。
         * 不启动服务、不改变生命周期/通知/前台语义；正式包内仅用于返回引用。
         */
        fun current(): MqtttService? = instanceRef?.get()
    }

    override fun onDestroy() {
        if (instanceRef?.get() === this) instanceRef = null
        super.onDestroy()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }

//        serviceScope.cancel()
//        disconnectFromBroker()
        Log.d("MqttService", "Service destroyed")
        try {
            serviceScope.cancel()
//            executor.shutdown()
            bluetoothScope.cancel() // 取消协程
            mqttClient.disconnect()
            if (wakeLock.isHeld) {
                wakeLock.release()
            }
        } catch (e: MqttException) {
            Log.e("MqttService", "Error disconnecting from MQTT broker", e)
        }
        hhandler.removeCallbacksAndMessages(null)
//        if (wakeLock.isHeld) {
//            wakeLock.release()
//        }
        DatabaseHelperInstance.getDatabaseHelper(applicationContext).close()
        // 可以在这里重新启动服务
    }
}