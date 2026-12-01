package com.jinyuni.dengbei_care.diag

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * 报警通知投递审计（AA-007 A-3 / D6-b）。
 *
 * D6-b 的事实是：`alarm_channel` 存在且 IMPORTANCE_HIGH，但报警时 `dumpsys notification`
 * 没有该渠道记录，无法区分“App 未 post”与“ROM/系统过滤”。本对象只补充可复核证据：
 *  - `areNotificationsEnabled()`（通知总开关）；
 *  - `alarm_channel` 是否存在及其 importance；
 *  - API >= 33 的 `POST_NOTIFICATIONS` 授权状态（API < 33 记 `na`，因为该权限不存在）；
 *  - `notify()` 前后的 `activeNotifications` 是否包含本通知 id（App 视角系统是否持有）；
 *  - `notify()` 抛异常时的类型/消息（截断、单行）。
 *
 * 约束（与 A-3 契约一致）：
 *  - **不改变用户可见行为**：是否发通知仍只由 `areNotificationsEnabled()` 决定（与改动前完全一致），
 *    不绕过系统限制、不降级为其它渠道、不改渠道 importance/声音/震动策略；
 *  - 不新增权限、不读系统私有数据、不调用系统设置；
 *  - 日志失败不得影响报警链路：所有写入包在 `try/catch(Throwable)` 内。
 *
 * 固定格式（logcat tag [TAG]）：
 * `NotificationAudit stage=<preflight|skip|post|notify_error|foreground> dev=<id> notifyId=<hash> ...`
 */
object NotificationAudit {

    const val TAG = "NotificationAudit"

    /** 与 `MqtttService.createNotificationChannel()` 中的报警渠道 id 一致（不改动）。 */
    const val CHANNEL_ID = "alarm_channel"

    // ---------- 固定原因串（证据按此匹配） ----------
    const val REASON_NOTIFICATIONS_DISABLED = "notifications_disabled"
    const val REASON_CHANNEL_MISSING = "channel_missing"
    const val REASON_CHANNEL_IMPORTANCE_NONE = "channel_importance_none"
    const val REASON_POST_NOTIFICATIONS_DENIED = "post_notifications_denied"

    const val STAGE_PREFLIGHT = "preflight"
    const val STAGE_SKIP = "skip"
    const val STAGE_POST = "post"
    const val STAGE_NOTIFY_ERROR = "notify_error"

    /** API 33+ 才有 POST_NOTIFICATIONS；更低版本记 `na`（不伪造“已授予”）。 */
    const val NA = "na"

    private const val MAX_MESSAGE_LENGTH = 120

    /**
     * 通知投递前可观测状态。纯数据，可由宿主机用例直接构造矩阵。
     */
    data class Snapshot(
        val sdkInt: Int,
        val notificationsEnabled: Boolean,
        val channelExists: Boolean,
        val channelImportance: Int?,
        val postNotificationsGranted: Boolean?,
        val channelReadable: Boolean = true
    ) {
        /** 既有门控：与改动前的 `if (!nm.areNotificationsEnabled()) return` 完全一致。 */
        val notifyAllowed: Boolean get() = notificationsEnabled
    }

    /**
     * 可能影响投递/可见性的原因（可多项）。空列表表示按当前观测没有已知阻塞。
     *
     * 注意：本列表只用于**解释**结果，不参与“是否调用 notify”的判断（那仍由 [Snapshot.notifyAllowed] 决定）。
     */
    fun blockers(s: Snapshot): List<String> {
        val out = ArrayList<String>(4)
        if (!s.notificationsEnabled) out += REASON_NOTIFICATIONS_DISABLED
        if (s.channelReadable && !s.channelExists) out += REASON_CHANNEL_MISSING
        if (s.channelImportance != null && s.channelImportance == NotificationManager.IMPORTANCE_NONE) {
            out += REASON_CHANNEL_IMPORTANCE_NONE
        }
        if (s.postNotificationsGranted == false) out += REASON_POST_NOTIFICATIONS_DENIED
        return out
    }

    /** `notify()` 前后 `activeNotifications` 的观测结果。 */
    data class ActiveState(val readable: Boolean, val count: Int, val contains: Boolean) {
        fun containsToken(): String = if (!readable) NA else contains.toString()
        fun countToken(): String = if (!readable) NA else count.toString()

        companion object {
            val UNREADABLE = ActiveState(readable = false, count = -1, contains = false)
        }
    }

    private fun postNotificationsToken(s: Snapshot): String =
        when (s.postNotificationsGranted) {
            null -> if (s.sdkInt >= Build.VERSION_CODES.TIRAMISU) "unknown" else NA
            true -> "granted"
            false -> "denied"
        }

    private fun importanceToken(s: Snapshot): String =
        if (!s.channelReadable) "unknown" else s.channelImportance?.toString() ?: NA

    private fun baseFields(devId: String, notifyId: Int): String =
        "dev=${if (devId.isBlank()) NA else devId} notifyId=$notifyId"

    /** 投递前：总开关、渠道、权限、原因。 */
    fun preflightLine(devId: String, notifyId: Int, s: Snapshot): String {
        val blockers = blockers(s).ifEmpty { listOf("-") }.joinToString(",")
        return "NotificationAudit stage=$STAGE_PREFLIGHT ${baseFields(devId, notifyId)}" +
                " notifyAllowed=${s.notifyAllowed}" +
                " notificationsEnabled=${s.notificationsEnabled}" +
                " channel=$CHANNEL_ID channelExists=${if (s.channelReadable) s.channelExists else "unknown"}" +
                " channelImportance=${importanceToken(s)}" +
                " postNotifications=${postNotificationsToken(s)}" +
                " sdk=${s.sdkInt} blockers=$blockers"
    }

    /** 因 `notificationsEnabled=false` 而保持既有“不 post”行为的路径（不再是静默 return）。 */
    fun skipLine(devId: String, notifyId: Int, s: Snapshot): String {
        val blockers = blockers(s).ifEmpty { listOf("-") }.joinToString(",")
        return "NotificationAudit stage=$STAGE_SKIP ${baseFields(devId, notifyId)}" +
                " notifyAllowed=${s.notifyAllowed}" +
                " notificationsEnabled=${s.notificationsEnabled}" +
                " channel=$CHANNEL_ID channelExists=${if (s.channelReadable) s.channelExists else "unknown"}" +
                " channelImportance=${importanceToken(s)}" +
                " postNotifications=${postNotificationsToken(s)}" +
                " sdk=${s.sdkInt} blockers=$blockers outcome=return_without_notify"
    }

    /** `notify()` 已调用：记录前后系统是否持有本通知 id。 */
    fun postedLine(
        devId: String,
        notifyId: Int,
        s: Snapshot,
        stage: String,
        before: ActiveState,
        after: ActiveState
    ): String {
        val blockers = blockers(s).ifEmpty { listOf("-") }.joinToString(",")
        return "NotificationAudit stage=$STAGE_POST ${baseFields(devId, notifyId)}" +
                " result=ok check=$stage" +
                " activeBeforeContains=${before.containsToken()} activeBeforeCount=${before.countToken()}" +
                " activeAfterContains=${after.containsToken()} activeAfterCount=${after.countToken()}" +
                " notificationsEnabled=${s.notificationsEnabled}" +
                " channelExists=${if (s.channelReadable) s.channelExists else "unknown"}" +
                " channelImportance=${importanceToken(s)}" +
                " postNotifications=${postNotificationsToken(s)}" +
                " blockers=$blockers"
    }

    /** `notify()` 抛异常：类型 + 单行截断消息（不含凭据）。 */
    fun errorLine(devId: String, notifyId: Int, s: Snapshot, error: Throwable): String =
        "NotificationAudit stage=$STAGE_NOTIFY_ERROR ${baseFields(devId, notifyId)} result=exception" +
                " exception=${error.javaClass.name} message=${sanitizeMessage(error.message)}" +
                " notificationsEnabled=${s.notificationsEnabled}" +
                " channelExists=${if (s.channelReadable) s.channelExists else "unknown"}" +
                " channelImportance=${importanceToken(s)}" +
                " postNotifications=${postNotificationsToken(s)}"

    /** 异常消息压缩为单行并截断，避免多行日志把证据结构打散。 */
    fun sanitizeMessage(message: String?): String {
        if (message.isNullOrBlank()) return NA
        val single = message.replace('\n', ' ').replace('\r', ' ').trim()
        return if (single.length <= MAX_MESSAGE_LENGTH) {
            single
        } else {
            single.substring(0, MAX_MESSAGE_LENGTH) + "…"
        }
    }

    // ---------- Android 侧采集（全部独立保护，失败只降低证据精度） ----------

    fun capture(context: Context, nm: NotificationManagerCompat): Snapshot {
        var enabled = false
        try {
            enabled = nm.areNotificationsEnabled()
        } catch (t: Throwable) {
            Log.w(TAG, "areNotificationsEnabled failed: ${t.javaClass.simpleName}")
        }

        var readable = true
        var exists = false
        var importance: Int? = null
        try {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = manager.getNotificationChannel(CHANNEL_ID)
            exists = channel != null
            importance = channel?.importance
        } catch (t: Throwable) {
            readable = false
            Log.w(TAG, "getNotificationChannel failed: ${t.javaClass.simpleName}")
        }

        val post: Boolean? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            try {
                ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
                        PackageManager.PERMISSION_GRANTED
            } catch (t: Throwable) {
                null
            }
        } else {
            null
        }

        return Snapshot(
            sdkInt = Build.VERSION.SDK_INT,
            notificationsEnabled = enabled,
            channelExists = exists,
            channelImportance = importance,
            postNotificationsGranted = post,
            channelReadable = readable
        )
    }

    /** 本应用当前活动通知里是否含该 id（只查本应用的通知，不需要额外权限）。 */
    fun active(nm: NotificationManagerCompat, notifyId: Int): ActiveState = try {
        val active = nm.activeNotifications
        ActiveState(
            readable = true,
            count = active.size,
            contains = active.any { it.id == notifyId }
        )
    } catch (t: Throwable) {
        Log.w(TAG, "activeNotifications failed: ${t.javaClass.simpleName}")
        ActiveState.UNREADABLE
    }

    fun logPreflight(devId: String, notifyId: Int, s: Snapshot) = emit { preflightLine(devId, notifyId, s) }

    fun logSkip(devId: String, notifyId: Int, s: Snapshot) = emit { skipLine(devId, notifyId, s) }

    fun logPosted(
        devId: String,
        notifyId: Int,
        s: Snapshot,
        stage: String,
        before: ActiveState,
        after: ActiveState
    ) = emit { postedLine(devId, notifyId, s, stage, before, after) }

    fun logError(devId: String, notifyId: Int, s: Snapshot, error: Throwable) =
        emit { errorLine(devId, notifyId, s, error) }

    /** 审计日志写入独立保护：失败不得影响通知/报警/入库/上传。 */
    private fun emit(build: () -> String) {
        try {
            Log.i(TAG, build())
        } catch (t: Throwable) {
            // 只观察，不改业务结果
        }
    }
}
