package com.jinyuni.dengbei_care.diag

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-3（D6-b）通知投递审计的宿主机验证。
 *
 * 覆盖：禁用/渠道缺失/渠道 importance NONE/POST_NOTIFICATIONS 未授予/可投递的矩阵，
 * 既有门控（`areNotificationsEnabled` 决定是否 notify）不被改写，日志字段稳定，
 * 异常消息单行截断，activeNotifications 不可读时不伪造结论。
 */
class NotificationAuditTest {

    private fun snapshot(
        sdkInt: Int = 29,
        notificationsEnabled: Boolean = true,
        channelExists: Boolean = true,
        channelImportance: Int? = 4,
        postNotificationsGranted: Boolean? = null,
        channelReadable: Boolean = true
    ) = NotificationAudit.Snapshot(
        sdkInt = sdkInt,
        notificationsEnabled = notificationsEnabled,
        channelExists = channelExists,
        channelImportance = channelImportance,
        postNotificationsGranted = postNotificationsGranted,
        channelReadable = channelReadable
    )

    @Test
    fun legacyGateIsOnlyAreNotificationsEnabled() {
        // 改动前的门控：`if (!nm.areNotificationsEnabled()) return`
        assertTrue(snapshot().notifyAllowed)
        assertFalse(snapshot(notificationsEnabled = false).notifyAllowed)
        // API33 权限未授予时既有行为仍是“调用 notify（由系统丢弃）”，不改控制流
        assertTrue(snapshot(sdkInt = 33, postNotificationsGranted = false).notifyAllowed)
        // 渠道缺失时既有行为仍尝试 notify
        assertTrue(snapshot(channelExists = false, channelImportance = null).notifyAllowed)
    }

    @Test
    fun blockersCoverDisabledChannelAndPermission() {
        assertEquals(
            listOf(NotificationAudit.REASON_NOTIFICATIONS_DISABLED),
            NotificationAudit.blockers(snapshot(notificationsEnabled = false))
        )
        assertEquals(
            listOf(NotificationAudit.REASON_CHANNEL_MISSING),
            NotificationAudit.blockers(snapshot(channelExists = false, channelImportance = null))
        )
        assertEquals(
            listOf(NotificationAudit.REASON_CHANNEL_IMPORTANCE_NONE),
            NotificationAudit.blockers(snapshot(channelImportance = 0))
        )
        assertEquals(
            listOf(NotificationAudit.REASON_POST_NOTIFICATIONS_DENIED),
            NotificationAudit.blockers(snapshot(sdkInt = 33, postNotificationsGranted = false))
        )
        assertEquals(
            listOf(
                NotificationAudit.REASON_NOTIFICATIONS_DISABLED,
                NotificationAudit.REASON_CHANNEL_MISSING,
                NotificationAudit.REASON_POST_NOTIFICATIONS_DENIED
            ),
            NotificationAudit.blockers(
                snapshot(
                    sdkInt = 33,
                    notificationsEnabled = false,
                    channelExists = false,
                    channelImportance = null,
                    postNotificationsGranted = false
                )
            )
        )
        assertTrue(NotificationAudit.blockers(snapshot()).isEmpty())
    }

    @Test
    fun channelUnreadableIsNotReportedAsMissing() {
        val s = snapshot(channelExists = false, channelImportance = null, channelReadable = false)
        assertTrue(NotificationAudit.blockers(s).isEmpty())
        val line = NotificationAudit.preflightLine("6A002C00", 123, s)
        assertTrue(line.contains("channelExists=unknown"))
        assertTrue(line.contains("channelImportance=unknown"))
    }

    @Test
    fun preflightLineCarriesAllRequiredFields() {
        val s = snapshot(sdkInt = 33, notificationsEnabled = false, postNotificationsGranted = false)
        val line = NotificationAudit.preflightLine("6A002C00", 42, s)
        assertTrue(line.startsWith("NotificationAudit stage=preflight"))
        assertTrue(line.contains("dev=6A002C00"))
        assertTrue(line.contains("notifyId=42"))
        assertTrue(line.contains("notifyAllowed=false"))
        assertTrue(line.contains("notificationsEnabled=false"))
        assertTrue(line.contains("channel=alarm_channel"))
        assertTrue(line.contains("channelExists=true"))
        assertTrue(line.contains("channelImportance=4"))
        assertTrue(line.contains("postNotifications=denied"))
        assertTrue(line.contains("sdk=33"))
        assertTrue(line.contains("blockers=notifications_disabled,post_notifications_denied"))
    }

    @Test
    fun postNotificationsTokenIsNaBelowApi33() {
        val line = NotificationAudit.preflightLine("6A002C00", 7, snapshot(sdkInt = 29))
        assertTrue(line.contains("postNotifications=na"))
        assertFalse(line.contains("granted"))
    }

    @Test
    fun skipLineIsNotSilent() {
        val line = NotificationAudit.skipLine(
            "6A002C00", 42, snapshot(notificationsEnabled = false)
        )
        assertTrue(line.contains("stage=skip"))
        assertTrue(line.contains("notificationsEnabled=false"))
        assertTrue(line.contains("blockers=notifications_disabled"))
        assertTrue(line.contains("outcome=return_without_notify"))
        // 既有用户可见行为保持不变（不发通知），因此明确记录“未调用 notify”
        assertFalse(line.contains("result=ok"))
    }

    @Test
    fun postedLineRecordsActiveBeforeAndAfter() {
        val line = NotificationAudit.postedLine(
            devId = "6A002C00",
            notifyId = 42,
            s = snapshot(),
            stage = "immediate",
            before = NotificationAudit.ActiveState(readable = true, count = 1, contains = false),
            after = NotificationAudit.ActiveState(readable = true, count = 2, contains = true)
        )
        assertTrue(line.startsWith("NotificationAudit stage=post"))
        assertTrue(line.contains("check=immediate"))
        assertTrue(line.contains("activeBeforeContains=false activeBeforeCount=1"))
        assertTrue(line.contains("activeAfterContains=true activeAfterCount=2"))
        assertTrue(line.contains("result=ok"))
    }

    @Test
    fun unreadableActiveStateIsNaNotFalse() {
        val line = NotificationAudit.postedLine(
            devId = "6A002C00",
            notifyId = 42,
            s = snapshot(),
            stage = "delayed_800ms",
            before = NotificationAudit.ActiveState.UNREADABLE,
            after = NotificationAudit.ActiveState.UNREADABLE
        )
        assertTrue(line.contains("activeBeforeContains=na activeBeforeCount=na"))
        assertTrue(line.contains("activeAfterContains=na activeAfterCount=na"))
    }

    @Test
    fun errorLineRecordsTypeAndSanitizedMessage() {
        val error = IllegalStateException("post failed\nsecond line " + "x".repeat(300))
        val line = NotificationAudit.errorLine("6A002C00", 42, snapshot(), error)
        assertTrue(line.startsWith("NotificationAudit stage=notify_error"))
        assertTrue(line.contains("result=exception"))
        assertTrue(line.contains("exception=java.lang.IllegalStateException"))
        assertFalse(line.contains("\n"))
        // 消息被截断（含省略号），不会把整段异常内容倒进日志
        assertTrue(line.contains("…"))
        assertEquals(
            NotificationAudit.NA,
            NotificationAudit.sanitizeMessage(null)
        )
        assertFalse(NotificationAudit.sanitizeMessage("a\nb").contains("\n"))
    }

    @Test
    fun logHelpersNeverThrow() {
        // 审计日志失败不得影响报警链路：以下调用只写 logcat，不应抛出
        val s = snapshot()
        NotificationAudit.logPreflight("6A002C00", 1, s)
        NotificationAudit.logSkip("6A002C00", 1, s)
        NotificationAudit.logError("6A002C00", 1, s, RuntimeException("boom"))
        NotificationAudit.logPosted(
            "6A002C00", 1, s, "immediate",
            NotificationAudit.ActiveState.UNREADABLE, NotificationAudit.ActiveState.UNREADABLE
        )
    }
}
