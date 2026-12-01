package com.jinyuni.dengbei_care.verification

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * AA-007 A-4 正式构建排除自检（源集/构建脚本静态核查）。
 *
 * 受控读数入口（`com.jinyuni.dengbei_care.atest`）只允许存在于 `app/src/atest/`：
 *  - `ATEST_INGEST` 在 `defaultConfig` 恒为 false，只有 `atest` 构建类型覆盖为 true；
 *  - `main` 源集与主清单不出现测试入口类/action；
 *  - `atest` 清单存在接收器并 `exported=true`，该清单只在 atest 源集。
 *
 * 本测试不依赖变体（`src/test` 会被各变体的单测任务复用），因此改用源码核查；
 * 实际 APK 的清单/dex 排除由 `assembleDebug` 产物的扫描证据证明。
 */
class AtestExclusionVerificationTest {

    @Test
    fun atestIngestFlagIsOffByDefaultAndOnOnlyForAtestBuildType() {
        val gradle = withoutComments(projectFile("app/build.gradle.kts").readText())
        val defaultBlock = block(gradle, "defaultConfig {")
        assertTrue(
            "defaultConfig 必须声明 ATEST_INGEST=false",
            defaultBlock.contains("buildConfigField(\"boolean\", \"ATEST_INGEST\", \"false\")")
        )

        val atestBlock = block(gradle, "create(\"atest\") {")
        assertTrue(
            "只有 atest 构建类型可把 ATEST_INGEST 置为 true",
            atestBlock.contains("buildConfigField(\"boolean\", \"ATEST_INGEST\", \"true\")")
        )
        assertEquals(
            "构建脚本中只允许出现一处 ATEST_INGEST=true",
            1,
            Regex("\"ATEST_INGEST\", \"true\"").findAll(gradle).count()
        )
    }

    @Test
    fun atestEntryClassPresenceMatchesBuildFlag() {
        // 同一测试源集会在 debug 与 atest 两个变体各跑一次：
        //   debug → ATEST_INGEST=false 且 atest 类不在 classpath；
        //   atest → ATEST_INGEST=true  且 atest 类在 classpath。
        val present = try {
            Class.forName("com.jinyuni.dengbei_care.atest.TestFeedReceiver")
            true
        } catch (_: ClassNotFoundException) {
            false
        }
        org.junit.Assert.assertEquals(
            "ATEST_INGEST 与 atest 入口类必须同进同出",
            java.lang.Boolean.valueOf(com.jinyuni.dengbei_care.BuildConfig.ATEST_INGEST),
            java.lang.Boolean.valueOf(present)
        )
    }

    @Test
    fun mainSourceAndMainManifestContainNoAtestEntry() {
        val mainDir = projectFile("app/src/main")
        val offenders = mainDir.walkTopDown()
            .filter { it.isFile && (it.extension == "kt" || it.extension == "xml") }
            .filter { file ->
                val text = if (file.extension == "kt") withoutComments(file.readText()) else file.readText()
                text.contains("com.jinyuni.dengbei_care.atest") ||
                        text.contains("TestFeedReceiver") ||
                        text.contains("AtestFeedCommand") ||
                        text.contains("atest.ENABLE") ||
                        text.contains("atest.FEED")
            }
            .map { it.path }
            .toList()
        assertEquals("main 不得包含 atest 入口: $offenders", emptyList<String>(), offenders)
    }

    @Test
    fun atestEntryLivesOnlyInAtestSourceSet() {
        val receiver = projectFile("app/src/atest/java/com/jinyuni/dengbei_care/atest/TestFeedReceiver.kt")
        assertTrue("atest 接收器必须存在于 atest 源集", receiver.isFile)
        val manifest = projectFile("app/src/atest/AndroidManifest.xml").readText()
        assertTrue(manifest.contains("android:name=\".atest.TestFeedReceiver\""))
        assertTrue("测试接收器只在 atest 清单内 exported", manifest.contains("android:exported=\"true\""))

        // 正式清单不得包含该组件
        val mainManifest = projectFile("app/src/main/AndroidManifest.xml").readText()
        assertFalse(mainManifest.contains("TestFeedReceiver"))
    }

    // ---------- helpers ----------

    private fun projectFile(relative: String): File {
        val candidates = listOf(File(relative), File("../$relative"), File("../$relative".removePrefix("../")))
        return candidates.firstOrNull { it.exists() }
            ?: error("not found: $relative (cwd=${File(".").absolutePath})")
    }

    /** 取从 `marker` 起第一个大括号块的文本（含 marker）。 */
    private fun block(code: String, marker: String): String {
        val start = code.indexOf(marker)
        assertTrue("marker not found: $marker", start >= 0)
        var depth = 0
        var i = code.indexOf('{', start)
        require(i >= 0) { "no brace after $marker" }
        val begin = i
        while (i < code.length) {
            when (code[i]) {
                '{' -> depth++
                '}' -> {
                    depth--
                    if (depth == 0) return code.substring(start, i + 1)
                }
            }
            i++
        }
        error("unbalanced braces after $marker at $begin")
    }

    private fun withoutComments(text: String): String =
        text.replace(Regex("/\\*.*?\\*/", RegexOption.DOT_MATCHES_ALL), "")
            .replace(Regex("//.*"), "")
}
