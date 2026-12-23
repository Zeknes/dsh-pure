package io.github.ccch1mneyyy.dsh_app.phone.skydive

import io.github.ccch1mneyyy.dsh_app.BuildConfig
import io.github.ccch1mneyyy.dsh_app.phone.PhonePolicies

class SkydiveSafetyGuard(
    private val policiesProvider: () -> PhonePolicies = { PhonePolicies() },
    private val installedPackage: String = BuildConfig.APPLICATION_ID,
) {
    sealed class Verdict {
        object Allow : Verdict()
        data class Block(val rule: String, val reason: String, val packageName: String? = null, val pauseSession: Boolean = true) : Verdict()
    }
    fun checkEnvironment(isLocked: Boolean, topPackage: String?): Verdict {
        if (isLocked) return Verdict.Block(rule = RULE_LOCKED, reason = "设备已锁屏，已拦截操控并等待人工解锁。")
        return checkPackage(topPackage)
    }
    fun checkPackage(pkg: String?): Verdict {
        if (pkg.isNullOrBlank()) return Verdict.Allow
        if (pkg in policiesProvider().denyPackages) return Verdict.Block(rule = RULE_DENY_LIST, reason = "当前应用位于用户配置的禁止名单，已熔断暂停。", packageName = pkg)
        return Verdict.Allow
    }
    fun checkKeyCode(keyCode: Int): Verdict {
        if (keyCode == KEYCODE_SLEEP || keyCode == KEYCODE_POWER) return Verdict.Block(rule = RULE_FORBIDDEN_KEY, reason = "已拦截息屏/电源键（keyCode=$keyCode）。", pauseSession = false)
        return Verdict.Allow
    }
    @Synchronized fun recordIdrFrame(sizeBytes: Int, topPackage: String? = null): Verdict = Verdict.Allow
    fun blockedLaunchPackages(): Set<String> = policiesProvider().denyPackages.toSet()
    companion object {
        const val SETTINGS_PACKAGE = "com.android.settings"
        const val RULE_LOCKED = "screen_locked"; const val RULE_SCREEN_OFF = "screen_off"
        const val RULE_OWN_APP = "own_app"; const val RULE_DENY_LIST = "deny_list"
        const val RULE_SECURITY_SYSTEM = "security_system_package"; const val RULE_SYSTEM_SETTINGS = "system_settings"
        const val RULE_SYSTEM_PACKAGE = "system_package"; const val RULE_FORBIDDEN_KEY = "forbidden_key"
        const val RULE_BLACK_FRAME = "black_frame_suspect"
        const val KEYCODE_POWER = 26; const val KEYCODE_SLEEP = 223
        const val SMALL_IDR_THRESHOLD_BYTES = 1_200; const val BLACK_FRAME_IDR_THRESHOLD = 3
    }
}
