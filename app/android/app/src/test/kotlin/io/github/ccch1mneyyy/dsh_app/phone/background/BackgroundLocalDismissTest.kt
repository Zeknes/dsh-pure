package io.github.ccch1mneyyy.dsh_app.phone.background

import org.junit.Assert.*
import org.junit.Test

class BackgroundLocalDismissTest {
    @Test fun thePrivateRequestIsOnlyIntegerOneOnTap() {
        assertTrue(BackgroundLocalDismiss.validRequest(Proto.OP_TAP, false, null))
        assertTrue(BackgroundLocalDismiss.validRequest(Proto.OP_TAP, true, 1))
        for (value in listOf(null, false, true, 0, 2, 1L, "1"))
            assertFalse("$value", BackgroundLocalDismiss.validRequest(Proto.OP_TAP, true, value))
        for (op in listOf(null, Proto.OP_LAUNCH, Proto.OP_OBSERVE, Proto.OP_TEXT, Proto.OP_SCROLL,
            Proto.OP_KEY, Proto.OP_COORDINATE, Proto.OP_RELEASE))
            assertFalse("$op", BackgroundLocalDismiss.validRequest(op, true, 1))
    }

    @Test fun missingAndSensitiveDescriptionFactsCannotAdmitTheFreshTarget() {
        val clickable = Proto.FLAG_CLICKABLE
        val safe = clickable or Proto.FLAG_DISMISS_DESCRIPTION_SAFE
        assertTrue(BackgroundLocalDismiss.freshTargetSafe(true, safe, emptyList(), true, false))
        assertFalse(BackgroundLocalDismiss.freshTargetSafe(true, safe, emptyList(), false, false))
        assertFalse(BackgroundLocalDismiss.freshTargetSafe(true, safe, emptyList(), true, true))
        assertFalse(BackgroundLocalDismiss.freshTargetSafe(false, safe, emptyList(), true, false))
        assertFalse(BackgroundLocalDismiss.freshTargetSafe(true, clickable, emptyList(), true, false))
        assertFalse(BackgroundLocalDismiss.freshTargetSafe(true, Proto.FLAG_DISMISS_DESCRIPTION_SAFE, emptyList(), true, false))
        assertFalse(BackgroundLocalDismiss.freshTargetSafe(true, safe, listOf("不可用"), true, false))
        for (flag in listOf(Proto.FLAG_PASSWORD, Proto.FLAG_SECRET, Proto.FLAG_EDITABLE, Proto.FLAG_SENSITIVE))
            assertFalse(BackgroundLocalDismiss.freshTargetSafe(true, safe or flag, emptyList(), true, false))
    }

}
