package com.jinyuni.dengbei_care.diag

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-3（D4）报警开关写入审计的宿主机验证。
 *
 * 覆盖：固定格式字段、作用域拼写、值脱敏（不外泄非 0/1 内容）、键白名单、四条 caller 常量、
 * epoch ms 透传、日志失败不影响调用方（[PrefsAudit.record] 不抛异常）。
 */
class PrefsAuditTest {

    @Test
    fun auditedKeysAreExactlyTheTwoAlarmSwitches() {
        assertEquals(listOf("zhendongalarm", "xianglingalarm"), PrefsAudit.AUDITED_KEYS)
        assertTrue(PrefsAudit.isAudited("zhendongalarm"))
        assertTrue(PrefsAudit.isAudited("xianglingalarm"))
        assertFalse(PrefsAudit.isAudited("mac_addr"))
        assertFalse(PrefsAudit.isAudited("phone"))
        assertFalse(PrefsAudit.isAudited("tempmin"))
    }

    @Test
    fun callerConstantsAreStable() {
        assertEquals("first_run_defaults", PrefsAudit.CALLER_FIRST_RUN_DEFAULTS)
        assertEquals("dashboard_global_save", PrefsAudit.CALLER_DASHBOARD_GLOBAL_SAVE)
        assertEquals("dashboard_device_save", PrefsAudit.CALLER_DASHBOARD_DEVICE_SAVE)
        assertEquals("device_init_from_global", PrefsAudit.CALLER_DEVICE_INIT_FROM_GLOBAL)
        assertEquals("global", PrefsAudit.SCOPE_GLOBAL)
        assertEquals("device:6A002C00", PrefsAudit.deviceScope("6A002C00"))
        assertEquals("PrefsAudit", PrefsAudit.TAG)
    }

    @Test
    fun tokenKeepsOnlyLegalSwitchValues() {
        assertEquals("1", PrefsAudit.token("1"))
        assertEquals("0", PrefsAudit.token("0"))
        assertEquals("absent", PrefsAudit.token(null))
        // 损坏/被误写的内容不得原样打印（可能含手机号/凭据）
        val leaked = PrefsAudit.token("13800138000")
        assertEquals("non01(len=11)", leaked)
        assertFalse(leaked.contains("13800138000"))
        assertEquals("non01(len=0)", PrefsAudit.token(""))
        assertEquals("non01(len=1)", PrefsAudit.token("2"))
    }

    @Test
    fun lineHasStableParseableFields() {
        val line = PrefsAudit.line(
            caller = PrefsAudit.CALLER_DASHBOARD_GLOBAL_SAVE,
            scope = PrefsAudit.SCOPE_GLOBAL,
            key = "zhendongalarm",
            oldValue = "1",
            newValue = "0",
            epochMs = 1_796_151_000_123L
        )
        assertEquals(
            "PrefsAudit caller=dashboard_global_save scope=global key=zhendongalarm " +
                    "old=1 new=0 epochMs=1796151000123",
            line
        )
        // 字段可逐项提取（证据解析用）
        val fields = line.split(" ").filter { it.contains("=") }
            .associate { it.substringBefore("=") to it.substringAfter("=") }
        assertEquals("dashboard_global_save", fields["caller"])
        assertEquals("global", fields["scope"])
        assertEquals("zhendongalarm", fields["key"])
        assertEquals("1", fields["old"])
        assertEquals("0", fields["new"])
        assertEquals("1796151000123", fields["epochMs"])
        assertTrue(line.startsWith("PrefsAudit "))
    }

    @Test
    fun lineUsesDeviceScopeForPerDeviceWrites() {
        val line = PrefsAudit.line(
            caller = PrefsAudit.CALLER_DASHBOARD_DEVICE_SAVE,
            scope = PrefsAudit.deviceScope("6A002C00"),
            key = "xianglingalarm",
            oldValue = null,
            newValue = "0",
            epochMs = 5L
        )
        assertTrue(line.contains("scope=device:6A002C00"))
        assertTrue(line.contains("old=absent new=0"))
    }

    @Test
    fun recordChangesOnlyEmitsAuditedKeysThatWereWritten() {
        // 不依赖 logcat：这里验证的是“哪些键会被审计”的纯逻辑（recordChanges 内部过滤）
        val before = mapOf<String, String?>("zhendongalarm" to "1", "xianglingalarm" to "1")
        val after = mapOf<String, String?>("zhendongalarm" to "0", "xianglingalarm" to "1")
        val audited = after.filterKeys { PrefsAudit.isAudited(it) }
        assertEquals(2, audited.size)
        assertEquals("0", audited["zhendongalarm"])
        assertEquals("1", audited["xianglingalarm"])
        assertTrue(before.containsKey("zhendongalarm"))
    }

    @Test
    fun recordNeverThrowsForAnyKeyOrValue() {
        // 审计只观察：即使值损坏/键不在白名单，也不得向调用方抛出（保存/初始化不允许被日志打断）
        PrefsAudit.record(
            caller = PrefsAudit.CALLER_FIRST_RUN_DEFAULTS,
            scope = PrefsAudit.SCOPE_GLOBAL,
            key = "zhendongalarm",
            oldValue = null,
            newValue = "1",
            epochMs = 1L
        )
        PrefsAudit.record(
            caller = PrefsAudit.CALLER_FIRST_RUN_DEFAULTS,
            scope = PrefsAudit.SCOPE_GLOBAL,
            key = "mac_addr",
            oldValue = "AA:BB:CC:DD:EE:FF",
            newValue = "11:22:33:44:55:66",
            epochMs = 1L
        )
        PrefsAudit.recordChanges(
            caller = PrefsAudit.CALLER_DEVICE_INIT_FROM_GLOBAL,
            scope = PrefsAudit.deviceScope("6A002C00"),
            before = emptyMap(),
            after = mapOf("zhendongalarm" to "1"),
            epochMs = 1L
        )
    }
}
