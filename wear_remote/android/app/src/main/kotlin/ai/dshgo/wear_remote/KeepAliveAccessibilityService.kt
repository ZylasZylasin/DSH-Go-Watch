package ai.dshgo.wear_remote

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent

/**
 * 保活用无障碍服务：只声明、不读取任何窗口内容（canRetrieveWindowContent=false）。
 * 用户手动在系统「无障碍」里开启后，系统会把本应用视为无障碍服务，减少被回收。
 */
class KeepAliveAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // 不做任何事
    }

    override fun onInterrupt() {
        // 不做任何事
    }
}
