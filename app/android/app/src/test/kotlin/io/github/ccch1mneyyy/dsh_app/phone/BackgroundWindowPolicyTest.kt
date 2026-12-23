package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BackgroundWindowPolicyTest {
    private val action = PhoneAction.TapXY("b1", 1, 1)

    private fun visualFor(windowPackage: String): VisualTarget {
        val window = VisualScope.Background("display", PhoneAppIdentity(windowPackage, 10123), Any())
        val node = TargetInfo("b1", 1, "button", "Details", null, null, false, false, false)
        return VisualTarget(window, node)
    }

    @Test fun approvedBackgroundWindowKeepsUnknownTargetAppOnCoordinateConfirmation() {
        val tasks = PhoneTasks()
        val owner = (tasks.begin() as PhoneTasks.Begin.Go).owner
        val windowPackage = "example.approved"
        assertTrue(tasks.confirmIfCurrent(owner, pkg = windowPackage))
        val gate = SafetyGate({ PhonePolicies(confirmMode = ConfirmMode.ASK) }, tasks, { null })
        val verdict = gate.checkVisual(action, visualFor(windowPackage), owner) as SafetyGate.Verdict.Confirm
        assertEquals("tap_xy", verdict.reason)
        assertNull(verdict.packageName)
    }
}
