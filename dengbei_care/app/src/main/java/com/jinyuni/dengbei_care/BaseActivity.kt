package com.jinyuni.dengbei_care

import android.os.Bundle
import android.util.Log
import android.view.MotionEvent
import androidx.appcompat.app.AppCompatActivity
import com.jinyuni.dengbei_care.ui.home.HomeViewModel

open class BaseActivity : AppCompatActivity() {

    private companion object {
        private const val TAG = "BaseActivity"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 其他初始化代码
    }

    /**
     * 任意触屏（ACTION_DOWN）静音（AA-007 A-1 / D-42）。
     *
     * 原实现覆写 `onTouchEvent`，只有未被子 View 消费的触摸才会到达 Activity，
     * 因此首页卡片下方、标题栏、内容顶部窄条、列表空白大多无法静音（D3）。
     * 改为在 `dispatchTouchEvent` 中“先观察、后放行”：
     *  - ACTION_DOWN 时统一取消当前铃声与震动，并清除卡片报警状态；
     *  - 之后 `return super.dispatchTouchEvent(ev)`，触摸继续按原有链路分发，
     *    卡片点击、底部导航、停止/启动按钮逻辑不变；
     *  - 不改变守护状态、参数、数据库。
     */
    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (ev.actionMasked == MotionEvent.ACTION_DOWN) {
            AlarmSilencer.silence(this, "activity_touch")
            try {
                val homeViewModel = HomeViewModel.getInstance(application)
                // 触屏清掉所有设备的报警状态（仅 UI 状态，不动守护/参数/数据库）
                homeViewModel.clearAllDeviceAlarms()
            } catch (t: Throwable) {
                Log.w(TAG, "clearAllDeviceAlarms failed: ${t.message}")
            }
        }
        return super.dispatchTouchEvent(ev)
    }
}
