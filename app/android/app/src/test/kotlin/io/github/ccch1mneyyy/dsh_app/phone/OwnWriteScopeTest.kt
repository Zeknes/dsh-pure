package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.Assert.*
import org.junit.Test

class OwnWriteScopeTest {
    private val installed = SafetyRules.OWN_PACKAGE + ".test"
    private val other = "example.reader"
    private fun target(pkg: String?) = TargetInfo("s1", 1, "view", "", pkg, null, false, false, false)

    private fun gate(mode: ConfirmMode) = SafetyGate(
        { PhonePolicies(confirmMode = mode) },
        PhoneTasks().apply { begin() }, { null }, installedPackage = installed,
    )

    @Test fun ownActionsAreNotRefused() {
        for (mode in ConfirmMode.entries) {
            val gate = gate(mode)
            for (pkg in listOf(installed, SafetyRules.OWN_PACKAGE)) {
                for (kind in WriteKind.entries.filter { it != WriteKind.KEY }) {
                    assertTrue(gate.checkWrite(kind, target(pkg), pkg, null) !is SafetyGate.Verdict.Refuse)
                }
                assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.KEY, null, pkg, null))
            }
        }
    }

    @Test fun ownAppActionsAreNotRefusedOnEitherDisplay() {
        val gate = gate(ConfirmMode.ALWAYS)
        assertTrue(gate.checkWrite(WriteKind.TYPE, target(installed), other, null) !is SafetyGate.Verdict.Refuse)
        assertTrue(gate.checkWrite(WriteKind.TAP, target(other), other, null) !is SafetyGate.Verdict.Refuse)
    }

    @Test fun planCardDoesNotOfferAnOwnAppGrant() {
        val gate = gate(ConfirmMode.ASK)
        val ownApps = mapOf(installed to null, SafetyRules.OWN_PACKAGE to null)
        val mixed = gate.checkPlanApps(ownApps + (other to null)) as SafetyGate.Verdict.Confirm
        assertEquals(setOf(installed, SafetyRules.OWN_PACKAGE, other), mixed.request.appPackages)
    }
}
