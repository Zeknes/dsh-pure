package io.github.ccch1mneyyy.dsh_app.phone.a11y

import io.github.ccch1mneyyy.dsh_app.phone.SafetyRules
import io.github.ccch1mneyyy.dsh_app.phone.VisualBounds
import org.junit.Assert.*
import org.junit.Test

class MainCoordinateBudgetFactsTest {
    private val screen = Box(0, 0, 400, 800)
    private val targetBounds = Box(20, 480, 180, 520)

    private fun windows(vararg targets: UiNode): List<UiWindow> {
        val fillers = (0 until 80).map { index ->
            UiNode(className = "android.widget.Button", text = "item$index " + "ordinary content ".repeat(5),
                clickable = true, bounds = Box(200, 100 + index * 4, 380, 104 + index * 4))
        }
        val children = fillers + targets
        return listOf(UiWindow(1, WindowKind.APP, "example.app", null, screen,
            UiNode(className = "android.widget.FrameLayout", bounds = screen, children = children)))
    }

    private fun formatted(windows: List<UiWindow>): FormattedScreen = ScreenFormat.format(
        ScreenInput("s1", "Example", "example.app", 400, 800, false, windows))

    private fun observation(windows: List<UiWindow>) = ScreenObservation(
        "example.app", windows, screen, false, false, false, ScreenFormat.observationKeys(windows))

    @Test fun anUnchangedHiddenDescriptionKeepsCoordinateReuse() {
        fun capture() = windows(UiNode(className = "android.widget.Button", text = "继续", desc = "更多选项",
            clickable = true, bounds = targetBounds))
        assertTrue(observation(capture()).reusableCoordinates(observation(capture())))
    }

    @Test fun observationDescriptionsKeepNumberMasking() {
        val captured = windows(UiNode(className = "android.widget.Button", text = "继续", desc = "4111111111111111",
            clickable = true, bounds = targetBounds))
        val keys = ScreenFormat.observationKeys(captured).joinToString("\n")
        assertFalse(keys.contains("4111111111111111"))
        assertTrue(keys.contains("«银行卡 ****1111»"))
    }
}
