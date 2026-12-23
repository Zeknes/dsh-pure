package io.github.ccch1mneyyy.dsh_app.phone.a11y

import org.junit.Assert.*
import org.junit.Test

class NativeSecretPathTest {
    private val frame = Box(0, 0, 400, 800)
    private val far = Box(250, 620, 390, 680)
    private fun windows(vararg nodes: UiNode) = listOf(UiWindow(1, WindowKind.APP, "example.app", null, frame,
        UiNode(bounds = frame, children = nodes.toList())))
    private fun observe(windows: List<UiWindow>, unavailable: Boolean = false, incomplete: Boolean = false,
                        keyboard: Boolean? = false,
                        imagePackages: Set<String>? = windows.mapNotNull { it.packageName }.toSet()) =
        ScreenObservation("example.app", windows, frame, keyboard, unavailable, incomplete,
            ScreenFormat.observationKeys(windows), imagePackages = imagePackages)
    private fun password(bounds: Box = far) = UiNode(bounds = bounds, password = true, editable = true)
    private fun point(current: ScreenObservation, previous: ScreenObservation = current,
                      x: Int = 80, y: Int = 70, unlocked: Boolean = false) =
        current.reusableCoordinates(previous, x, y, x, y, unlocked)

    @Test fun changedUnreadabilityIncompleteRootsAndUnknownImageSourcesStillRefuse() {
        val known = observe(windows(password()))
        val states = listOf(observe(windows(password()), unavailable = true),
            observe(windows(password()), incomplete = true),
            observe(windows(password()), imagePackages = null))
        for (state in states) for (unlocked in listOf(false, true)) {
            assertFalse(point(state, known, unlocked = unlocked))
            assertFalse(point(known, state, unlocked = unlocked))
        }
    }

    @Test fun unlockDoesNotPermitChangedWindowContextOrContent() {
        val known = observe(windows(password()))
        val changedWindow = observe(listOf(UiWindow(2, WindowKind.APP, "example.app", null, frame,
            UiNode(bounds = frame, children = listOf(password())))))
        val changedContent = observe(windows(password(), UiNode(bounds = Box(0,0,100,40), text = "New content")))
        assertFalse(point(changedWindow, known, unlocked = true))
        assertFalse(point(changedContent, known, unlocked = true))
    }

    @Test fun aSeparateSecretDoesNotRestoreWholePageOrKeyboardEquality() {
        fun page(label: String, ticker: String) = windows(password(),
            UiNode(bounds = Box(20, 40, 180, 100), text = label, clickable = true),
            UiNode(bounds = Box(20, 500, 180, 550), text = ticker))
        val previous = observe(page("Continue", "Before"))
        val distant = observe(page("Continue", "After"), keyboard = null)
        assertTrue(point(distant, previous))
        assertTrue(point(distant, previous, unlocked = true))
        assertFalse(distant.reusableCoordinates(previous))
        val local = observe(page("Pay", "After"), keyboard = null)
        assertFalse(point(local, previous, unlocked = true))
    }

}
