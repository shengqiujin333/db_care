package com.jinyuni.dengbei_care.diag

import android.content.SharedPreferences
import android.util.Log

/**
 * 报警开关写入审计（AA-007 A-3 / D4）。
 *
 * 目的：D4（`zhendongalarm`/`xianglingalarm` 在无测试保存动作时变为 0）根因未定，
 * 需要能回答“是否由 App 某条路径写入、谁在何时写、旧值是什么”。本对象只**观察**：
 *  - 不写任何 prefs 键，不改变默认值/保存校验/设备初始化逻辑；
 *  - 不新增权限、不读系统私有数据；
 *  - 只审计 [AUDITED_KEYS] 两个开关，绝不打印整份 prefs、`mac_addr`/账号/凭据或完整手机号；
 *  - 值不做原样回显：只允许 `0`/`1`/`absent`/`non01(len=N)` 四种 token，避免损坏值把敏感内容带进 logcat；
 *  - 所有日志写入都包在 `try/catch(Throwable)` 内：logcat 失败绝不影响保存或报警。
 *
 * 固定格式（logcat tag [TAG]，一行一次写入，便于逐条 grep/解析）：
 * `PrefsAudit caller=<caller> scope=<global|device:ID> key=<key> old=<token> new=<token> epochMs=<ms>`
 *
 * 四条调用路径（caller 常量）：
 *  - [CALLER_FIRST_RUN_DEFAULTS]        `MainActivity.setupDefaultPreferences`
 *  - [CALLER_DASHBOARD_GLOBAL_SAVE]     `DashboardFragment.saveCurrentValues`（全局扁平 key）
 *  - [CALLER_DASHBOARD_DEVICE_SAVE]     `DashboardFragment.saveCurrentValues`（`dev_<id>_<param>`）
 *  - [CALLER_DEVICE_INIT_FROM_GLOBAL]   `DeviceParamsBook.initFromGlobalIfAbsent`
 */
object PrefsAudit {

    const val TAG = "PrefsAudit"

    /** 审计覆盖的唯一存储文件名（与既有实现一致，不新增/迁移存储）。 */
    const val PREFS_NAME = "MyPrefs"

    // ---------- caller（固定字符串，测试与证据按此匹配） ----------
    const val CALLER_FIRST_RUN_DEFAULTS = "first_run_defaults"
    const val CALLER_DASHBOARD_GLOBAL_SAVE = "dashboard_global_save"
    const val CALLER_DASHBOARD_DEVICE_SAVE = "dashboard_device_save"
    const val CALLER_DEVICE_INIT_FROM_GLOBAL = "device_init_from_global"

    // ---------- scope ----------
    const val SCOPE_GLOBAL = "global"

    /** 单设备参数作用域：`device:<devId>` */
    fun deviceScope(devId: String): String = "device:$devId"

    /**
     * 只审计这两个开关（D4 直接对象）。其它键一律不打印，避免把凭据/手机号等带进日志。
     */
    val AUDITED_KEYS: List<String> = listOf("zhendongalarm", "xianglingalarm")

    /** 键不存在时的 token。 */
    const val TOKEN_ABSENT = "absent"

    fun isAudited(key: String): Boolean = AUDITED_KEYS.contains(key)

    /**
     * 值脱敏：只保留 `0`/`1`（本键的合法值域），不存在记 `absent`，
     * 其它内容只记录长度，避免损坏/被误写的数据（可能含敏感内容）出现在 logcat。
     */
    fun token(value: String?): String = when {
        value == null -> TOKEN_ABSENT
        value == VALUE_ON || value == VALUE_OFF -> value
        else -> "non01(len=${value.length})"
    }

    const val VALUE_ON = "1"
    const val VALUE_OFF = "0"

    /** 稳定单行格式（纯函数，便于宿主机断言）。 */
    fun line(
        caller: String,
        scope: String,
        key: String,
        oldValue: String?,
        newValue: String?,
        epochMs: Long
    ): String =
        "PrefsAudit caller=$caller scope=$scope key=$key old=${token(oldValue)} " +
                "new=${token(newValue)} epochMs=$epochMs"

    /** 写入前的快照：只取被审计的两个键，绝不遍历 `prefs.all`（避免整份 prefs 进入内存/日志）。 */
    fun snapshot(prefs: SharedPreferences): Map<String, String?> {
        val out = LinkedHashMap<String, String?>(AUDITED_KEYS.size)
        AUDITED_KEYS.forEach { key ->
            out[key] = try {
                prefs.getString(key, null)
            } catch (e: Throwable) {
                null
            }
        }
        return out
    }

    /**
     * 记录一组写入（`after` 中出现的被审计键逐条输出）。
     *
     * 无论 old 与 new 是否相同都会记录：`old=1 new=1` 同样是“该路径确实执行过”的证据，
     * 这对区分“App 未写”与“App 写了同样的值”是必要的。
     */
    fun recordChanges(
        caller: String,
        scope: String,
        before: Map<String, String?>,
        after: Map<String, String?>,
        epochMs: Long = System.currentTimeMillis()
    ) {
        AUDITED_KEYS.forEach { key ->
            if (after.containsKey(key)) {
                record(caller, scope, key, before[key], after[key], epochMs)
            }
        }
    }

    /** 记录单次写入。只接受被审计键；其它键直接忽略（不外泄）。 */
    fun record(
        caller: String,
        scope: String,
        key: String,
        oldValue: String?,
        newValue: String?,
        epochMs: Long = System.currentTimeMillis()
    ) {
        if (!isAudited(key)) return
        emit(line(caller, scope, key, oldValue, newValue, epochMs))
    }

    /** logcat 写入独立保护：审计失败不得影响保存/初始化/报警。 */
    private fun emit(text: String) {
        try {
            Log.i(TAG, text)
        } catch (t: Throwable) {
            // 审计只观察，不因日志失败改变业务结果
        }
    }
}
