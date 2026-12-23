package io.github.ccch1mneyyy.dsh_app.phone.background

import io.github.ccch1mneyyy.dsh_app.phone.PhoneAppIdentity
import io.github.ccch1mneyyy.dsh_app.phone.VisualBounds
import org.junit.Assert.*
import org.junit.Test

class BackgroundCoordinateBoundsTest {
    @Test fun validationCannotApproveAnUnacceptedOrMismatchedCandidate() {
        val state = BackgroundCoordinateImage()
        val receipt = BackgroundCoordinateImage.Receipt("nonce", 48, 48)
        var checks = 0
        state.candidate("b1", receipt)
        assertNull(state.take("b1") { checks++; true })
        state.accept("b1")
        assertNull(state.take("b1"))
        state.candidate("b2", receipt); state.accept("b2")
        assertNull(state.take("b1") { checks++; true })
        assertNull(state.take("b2"))
        assertEquals(0, checks)
    }
}
