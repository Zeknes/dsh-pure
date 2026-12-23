package io.github.ccch1mneyyy.dsh_app.phone.runtime

import io.github.ccch1mneyyy.dsh_app.phone.a11y.Box
import io.github.ccch1mneyyy.dsh_app.phone.a11y.ScreenFormat
import io.github.ccch1mneyyy.dsh_app.phone.a11y.ScreenInput
import io.github.ccch1mneyyy.dsh_app.phone.a11y.UiNode
import io.github.ccch1mneyyy.dsh_app.phone.a11y.UiWindow
import io.github.ccch1mneyyy.dsh_app.phone.a11y.WindowKind
import io.github.ccch1mneyyy.dsh_app.phone.a11y.secretFieldBounds
import org.junit.Assert.*
import org.junit.Test

class RuntimeSensitiveStopTest {
    private val bounds = Box(0, 0, 400, 800)
    private val run = RuntimeWait({ 1_000 }, stopOnSensitive = true)
    private fun windows(nodes: List<UiNode>) = listOf(UiWindow(1, WindowKind.APP, "example.app", null,
        bounds, UiNode(bounds = bounds, children = nodes)))

    @Test fun theNewGuardIsDisabledByDefaultWithoutInspectingTheTree() {
        val ordinaryRequest = RuntimeWait({ 1_000 })
        for (hidden in listOf(false, true)) {
            assertFalse(ordinaryRequest.shouldStopForSensitive(hidden))
        }
    }

    @Test fun anExplicitHiddenWindowStopsWithoutRequiringReadableFields() {
        assertTrue(run.shouldStopForSensitive(hidden = true))
    }

    @Test fun unknownContentAndOrdinaryTextAreNotInventedSensitiveEvidence() {
        val ordinary = windows(listOf(
            UiNode(text = "Login, password and verification code help", bounds = Box(20, 20, 380, 70)),
            UiNode(editable = true, hint = "Search", text = "password verification code otp", showingHint = false,
                bounds = Box(20, 100, 380, 150)),
        ))
        val unknown = listOf(UiWindow(1, WindowKind.APP, null, null, bounds, null))
        for (captured in listOf(ordinary, unknown, emptyList())) {
            assertTrue(secretFieldBounds(captured).isEmpty())
            assertFalse(run.shouldStopForSensitive(hidden = false))
        }
    }

    }
