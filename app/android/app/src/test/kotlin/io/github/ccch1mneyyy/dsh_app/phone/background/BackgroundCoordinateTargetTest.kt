package io.github.ccch1mneyyy.dsh_app.phone.background

import io.github.ccch1mneyyy.dsh_app.phone.*
import io.github.ccch1mneyyy.dsh_app.phone.a11y.ImageGeometry
import io.github.ccch1mneyyy.dsh_app.phone.a11y.ImageObservation
import io.github.ccch1mneyyy.dsh_app.phone.a11y.VisualFrame
import org.junit.Assert.*
import org.junit.Test

class BackgroundCoordinateTargetTest {
    private val app = PhoneAppIdentity("example.app", 10123)
    private val viewport = VisualBounds(0, 0, 100, 100)
    private val payBounds = VisualBounds(60, 60, 90, 90)
    private val ordinaryBounds = VisualBounds(5, 5, 35, 35)
    private fun pay(index: Int = 301, bounds: VisualBounds = payBounds) =
        BackgroundCoordinateTarget.from(index, bounds, viewport, "支付", null, null, null)!!
    private fun state(targets: List<BackgroundCoordinateTarget> = listOf(pay())) =
        BackgroundCoordinateImage().apply {
            publishScope("b1", true, "owner", app)
            candidate("b1", BackgroundCoordinateImage.Receipt("nonce", 100, 100),
                mapOf(1 to ordinaryBounds), sensitiveTargets = targets)
        }

    @Test fun malformedOptionalActionFactsCannotBecomeATargetOrDiscardTheImage() {
        val box = intArrayOf(60, 60, 90, 90)
        for (decoded in listOf(
            BackgroundCoordinateTarget.parse(null, box, arrayOf("支付"), 100, 100),
            BackgroundCoordinateTarget.parse(intArrayOf(1), box, arrayOf<Any>(1), 100, 100),
            BackgroundCoordinateTarget.parse(intArrayOf(601), box, arrayOf("支付"), 100, 100),
            BackgroundCoordinateTarget.parse(intArrayOf(1), box, arrayOf("Next"), 100, 100),
            BackgroundCoordinateTarget.parse(intArrayOf(1), intArrayOf(-1, 0, 20, 20), arrayOf("支付"), 100, 100),
            BackgroundCoordinateTarget.parse(intArrayOf(1, 1), box + box, arrayOf("支付", "删除"), 100, 100),
        )) {
            assertTrue(decoded.isEmpty())
            val state = state(decoded).apply { accept("b1") }
            assertNull(state.sensitiveTargetAt("b1", 70, 70))
            assertNotNull(state.take("b1"))
        }
    }
}
