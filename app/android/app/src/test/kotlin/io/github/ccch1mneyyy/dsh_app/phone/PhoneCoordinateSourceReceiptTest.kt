package io.github.ccch1mneyyy.dsh_app.phone

import java.time.ZoneId
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import org.junit.After
import org.junit.Assert.*
import org.junit.Test

/** Real Core, Gate and owner ledger; the driver port records input and source-check order. */
class PhoneCoordinateSourceReceiptTest {
    private val tasks = PhoneTasks()
    private val ledger = PhoneTaskObservations(tasks)
    @Volatile private var policies = PhonePolicies()
    private var confirmations = 0
    private var sourceChecks = 0
    private val main = Driver(PhoneScreen.MAIN)
    private val background = Driver(PhoneScreen.BACKGROUND)
    private val core = PhoneCore(object : PhoneEnv {
        override fun enabled() = true
        override fun policies() = policies
        override fun isLocked() = false
        override fun gate() = object : UserGate {
            override fun confirm(request: ConfirmRequest): Decision { confirmations++; return Decision.ALLOW_ONCE }
            override fun handoff(reason: String, timeoutMs: Long) = error("unexpected handoff")
            override fun status(text: String?) {}
        }
        override fun driver(screen: PhoneScreen) = if (screen == PhoneScreen.MAIN) main else background
        override fun driver(screen: PhoneScreen, owner: PhoneTasks.Owner) = ledger.bind(driver(screen), owner)
        override fun a11yState() = A11yState.CONNECTED
        override fun backgroundUnavailable() = "unavailable"
        override fun zone() = ZoneId.of("UTC")
        override fun notifyFix(kind: String) {}
        override fun sleep(ms: Long) {}
        override fun system(): SystemApi = error("unused")
    }, tasks, ActionLog())

    private class Driver(override val screen: PhoneScreen) : PhoneDriver {
        var writes = 0
        var execute: ((PhoneAction, () -> Boolean, (Set<String>) -> Boolean) -> ActionResult)? = null
        private val scope = VisualScope.Main(Any(), Any(), 1, "example.app")
        override fun availability() = Availability(true)
        override fun foregroundPackage() = "example.app"
        override fun observe(detail: Boolean, image: Boolean) =
            ScreenSnapshot("${screen.prefix}1", "screen", "Example", "example.app")
        override fun target(screenId: String, elementId: Int) = TargetInfo(screenId, elementId,
            "button", "ordinary", "example.app", "Example", false, false, false)
        override fun visualScope(screenId: String) = scope.takeIf { screen == PhoneScreen.MAIN }
        override fun coordinateTarget(action: PhoneAction.TapXY) = VisualTarget(
            visualScope(action.screenId)?.takeIf { action.gesture == PhoneAction.CoordinateGesture.TAP },
            target(action.screenId, 1))
        override fun collect(screenId: String, listElementId: Int, maxPages: Int, until: String?): CollectResult = error("unused")
        override fun open(target: PhoneAppIdentity): ActionResult = error("unused")
        override fun perform(action: PhoneAction): ActionResult = error("missing admission")
        override fun perform(action: PhoneAction, allowed: () -> Boolean,
                             coordinateAdmission: ((() -> Boolean) -> Boolean)?,
                             actionSourcesAllowed: (Set<String>) -> Boolean): ActionResult =
            checkNotNull(execute)(action, allowed, actionSourcesAllowed)
    }

    private fun observe(background: Boolean = false) {
        assertFalse(core.call(PhoneToolCatalog.SCREEN, mapOf("background" to background)).isError)
    }
    private fun coordinate(gesture: PhoneAction.CoordinateGesture = PhoneAction.CoordinateGesture.TAP,
                           background: Boolean = false): ToolOutput {
        val args = mutableMapOf<String, Any>("observation" to if (background) "b1" else "s1",
            "x" to 2, "y" to 3, "action" to gesture.name.lowercase())
        if (gesture == PhoneAction.CoordinateGesture.SWIPE) { args["x2"] = 5; args["y2"] = 6 }
        return core.call(PhoneToolCatalog.TAP_XY, args)
    }
    @After fun close() = core.worker.shutdown()


    @Test fun anUnrelatedSourceChangeKeepsOneCoordinateWrite() {
        observe()
        main.execute = { _, allowed, sourcesAllowed ->
            assertTrue(allowed())
            policies = policies.copy(denyPackages = listOf("unrelated.app"))
            sourceChecks++
            val accepted = sourcesAllowed(setOf("example.app", "cover.app"))
            if (accepted) main.writes++
            ActionResult(accepted, "done")
        }
        val result = coordinate()
        assertFalse(result.text, result.isError)
        assertEquals(1, main.writes); assertEquals(1, sourceChecks); assertEquals(1, confirmations)
    }


}
