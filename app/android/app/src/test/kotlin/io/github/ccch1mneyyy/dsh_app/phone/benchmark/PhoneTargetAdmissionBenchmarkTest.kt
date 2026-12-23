package io.github.ccch1mneyyy.dsh_app.phone.benchmark

import io.github.ccch1mneyyy.dsh_app.phone.*
import io.github.ccch1mneyyy.dsh_app.phone.a11y.*
import io.github.ccch1mneyyy.dsh_app.phone.runtime.PlanOutcome
import org.junit.Assert.*
import org.junit.Test

/** Real Core confirmations and literal dispatch, using the existing device clock and driver seam. */
class PhoneTargetAdmissionBenchmarkTest {
    private fun frame(text: String, id: String) = DeviceFrame(listOf(UiWindow(1, WindowKind.APP,
        DeviceFrame.PACKAGE, null, DeviceFrame.DISPLAY, UiNode(bounds = DeviceFrame.DISPLAY, children = listOf(
            UiNode(ref = 1, className = "android.widget.Button", text = text, clickable = true,
                viewId = id, bounds = Box(20, 40, 120, 80)))))))
    private val literal = mapOf("steps" to listOf(mapOf("do" to "tap", "on" to mapOf("role" to "button"))))

    @Test fun anOrdinalStopsWhenEitherDispatchCaptureMissesAnApplicationWindow() = targetCoverageAtDispatch(indexed = true)

    @Test fun aUniqueLiteralStillActsWhenAnotherTargetWindowWasNotCaptured() = targetCoverageAtDispatch(indexed = false)

    private fun targetCoverageAtDispatch(indexed: Boolean) {
        val front = frame("Continue", "front")
        val back = frame("Other", "back").windows.single().let {
            UiWindow(2, WindowKind.APP, "another.app", it.title, it.bounds, it.root)
        }
        val complete = front.copy(windows = front.windows + back)
        val capturedFront = complete.copy(windows = front.windows, targetComplete = false)
        for (changeAfterMs in listOf(6L, 11L)) {
            val transitions = if (indexed) emptyList() else listOf(DeviceTransition("tap", "front", capturedFront,
                readyMs = 0, eventsMs = listOf(0), dispatchMs = 0))
            val scenario = BenchmarkScenario("literal-target-coverage", complete, transitions, emptyList())
            PhoneBenchmarkFixture(scenario, BenchmarkWaitPolicy.RUNTIME).use { fixture ->
                assertFalse(fixture.core.call("screen", mapOf("image" to false)).isError)
                fixture.clock.schedule(changeAfterMs, accessibility = false) { fixture.driver.afterUser(capturedFront) }
                val selector = if (indexed) mapOf("role" to "button", "index" to 0) else mapOf("view_id" to "front")
                val readsBefore = fixture.driver.screenReads
                val output = fixture.core.call("run", mapOf("steps" to listOf(mapOf("do" to "tap", "on" to selector))))
                assertEquals(output.text, indexed, output.isError)
                assertEquals(if (indexed) PlanOutcome.AMBIGUOUS else PlanOutcome.DONE, output.nativePlanResult!!.outcome)
                assertEquals(if (indexed) 0 else 1, fixture.driver.actions)
                if (indexed) {
                    assertTrue(output.text, output.text.contains("不完整"))
                    assertTrue(fixture.driver.dispatchedTargets.isEmpty())
                    assertEquals(if (changeAfterMs == 6L) 3 else 4, fixture.driver.screenReads)
                    assertEquals(if (changeAfterMs == 6L) 2 else 3, fixture.driver.screenReads - readsBefore)
                } else {
                    assertEquals("front", fixture.driver.dispatchedTargets.single().viewId)
                    assertEquals(5, fixture.driver.screenReads - readsBefore)
                }
                fixture.finish(2, output.text.length.toLong())
            }
        }
    }

    @Test fun aScreenshotOnlyRestrictionKeepsTheMatchingReasonAndReadableScreen() = matchingRefusalVisibility(hidden = false)

    @Test fun hiddenAccessibilityContentDoesNotSupplyTheReplacementLabel() = matchingRefusalVisibility(hidden = true)

    @Test fun aReplacementDiagnosticDoesNotPublishANewLabelAfterReadPermissionChanges() {
        val privateLabel = "PRIVATE_NEW_LABEL"
        val outputs = listOf(1L, 6L).map { changeAfterMs ->
            // The two captures are the Core target lookup and the final driver dispatch lookup.
            val scenario = BenchmarkScenario("replacement-read-revoked", frame("Continue", "original"), emptyList(), emptyList())
            PhoneBenchmarkFixture(scenario, BenchmarkWaitPolicy.RUNTIME).use { fixture ->
                var policy = PhonePolicies(autoDismissEnabled = false)
                val env = object : PhoneEnv by fixture.env { override fun policies() = policy }
                val core = PhoneCore(env, fixture.tasks, ActionLog(clock = { fixture.clock.now }), fixture.worker)
                assertFalse(core.call("screen", mapOf("image" to false)).isError)
                fixture.clock.schedule(changeAfterMs, accessibility = false) {
                    fixture.driver.afterUser(frame(privateLabel, "replacement"))
                    policy = policy.copy(denyPackages = listOf(DeviceFrame.PACKAGE))
                }
                val output = core.call("tap", mapOf("screen" to "s1", "id" to 1))
                assertTrue(output.text, output.isError)
                assertEquals(output.text, 1, fixture.driver.targetChangeRefusals)
                assertEquals(0, fixture.driver.actions)
                assertTrue(fixture.driver.dispatchedTargets.isEmpty())
                output.text
            }
        }
        assertTrue(outputs.joinToString("\n"), outputs.none { privateLabel in it })
    }


    private fun matchingRefusalVisibility(hidden: Boolean) {
        val replacement = "Replacement"
        val scenario = BenchmarkScenario("replacement-visibility", frame("Continue", "original"), emptyList(), emptyList())
        PhoneBenchmarkFixture(scenario, BenchmarkWaitPolicy.RUNTIME).use { fixture ->
            assertFalse(fixture.core.call("screen", mapOf("image" to false)).isError)
            fixture.driver.afterUser(frame(replacement, "replacement").copy(secure = !hidden, hidden = hidden))
            val readsBefore = fixture.driver.screenReads
            val output = fixture.core.call("tap", mapOf("screen" to "s1", "id" to 1))
            assertTrue(output.text, output.isError)
            assertEquals(1, fixture.driver.targetChangeRefusals)
            assertEquals(2, fixture.driver.screenReads)
            assertEquals(1, fixture.driver.screenReads - readsBefore)
            assertEquals(0, fixture.driver.actions)
            assertEquals(output.text, if (hidden) PlanOutcome.SENSITIVE else PlanOutcome.NOT_FOUND,
                output.nativePlanResult!!.outcome)
            if (hidden) assertFalse(output.text, replacement in output.text)
            else assertTrue(output.text, output.text.startsWith("原位置现在是「$replacement」"))
        }
    }

}
