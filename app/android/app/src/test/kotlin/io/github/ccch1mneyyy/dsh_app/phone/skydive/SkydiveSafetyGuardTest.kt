package io.github.ccch1mneyyy.dsh_app.phone.skydive

import io.github.ccch1mneyyy.dsh_app.phone.PhonePolicies
import org.junit.Assert.*
import org.junit.Test

class SkydiveSafetyGuardTest {
    @Test fun blocksLockedScreenImmediately() {
        val guard = SkydiveSafetyGuard(installedPackage = "io.github.ccch1mneyyy.dsh_app.test")
        val verdict = guard.checkEnvironment(isLocked = true, topPackage = "com.example.notes")
        assertTrue(verdict is SkydiveSafetyGuard.Verdict.Block)
        assertEquals(SkydiveSafetyGuard.RULE_LOCKED, (verdict as SkydiveSafetyGuard.Verdict.Block).rule)
    }
    @Test fun allowsSettingsSystemAndOwnPackages() {
        val guard = SkydiveSafetyGuard(installedPackage = "io.github.ccch1mneyyy.dsh_app.test")
        for (pkg in listOf("com.android.settings", "com.android.systemui", "com.android.permissioncontroller", "io.github.ccch1mneyyy.dsh_app.test", "com.eg.android.AlipayGphone")) {
            assertSame(SkydiveSafetyGuard.Verdict.Allow, guard.checkPackage(pkg))
        }
    }
    @Test fun blocksOnlyUserConfiguredDenyPackages() {
        val guard = SkydiveSafetyGuard(policiesProvider = { PhonePolicies(denyPackages = listOf("com.example.secretbank")) })
        assertTrue(guard.checkPackage("com.example.secretbank") is SkydiveSafetyGuard.Verdict.Block)
        assertSame(SkydiveSafetyGuard.Verdict.Allow, guard.checkPackage("com.example.notes"))
        assertEquals(setOf("com.example.secretbank"), guard.blockedLaunchPackages())
    }
    @Test fun blocksSleepAndPowerKeysWhileAllowingNormalKeys() {
        val guard = SkydiveSafetyGuard(installedPackage = "io.github.ccch1mneyyy.dsh_app.test")
        val sleep = guard.checkKeyCode(SkydiveSafetyGuard.KEYCODE_SLEEP) as SkydiveSafetyGuard.Verdict.Block
        assertEquals(SkydiveSafetyGuard.RULE_FORBIDDEN_KEY, sleep.rule); assertFalse(sleep.pauseSession)
        val power = guard.checkKeyCode(SkydiveSafetyGuard.KEYCODE_POWER) as SkydiveSafetyGuard.Verdict.Block
        assertEquals(SkydiveSafetyGuard.RULE_FORBIDDEN_KEY, power.rule)
        assertSame(SkydiveSafetyGuard.Verdict.Allow, guard.checkKeyCode(4))
        assertSame(SkydiveSafetyGuard.Verdict.Allow, guard.checkKeyCode(66))
    }
    @Test fun smallIdrFramesDoNotTrip() {
        val guard = SkydiveSafetyGuard(installedPackage = "io.github.ccch1mneyyy.dsh_app.test")
        repeat(5) { assertSame(SkydiveSafetyGuard.Verdict.Allow, guard.recordIdrFrame(500, "com.example.app")) }
    }
}
