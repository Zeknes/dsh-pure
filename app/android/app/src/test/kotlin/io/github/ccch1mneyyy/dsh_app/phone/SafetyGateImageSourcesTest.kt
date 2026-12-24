package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.Assert.*
import org.junit.Test

class SafetyGateImageSourcesTest {
    private fun screen() = ScreenSnapshot(
        "s1", "合法正文", "A", "example.a",
        image = byteArrayOf(1, 2), imageMime = "image/jpeg",
        readPackages = setOf("example.a"),
        imageReadPackages = linkedSetOf("example.a", "example.b"),
    )


    @Test fun screenshotRefusalKeepsReadableTextAndDropsOnlyTheImage() {
        val gate = SafetyGate({ PhonePolicies() }, PhoneTasks(), { null })
        val original = screen().copy(secure = true)
        val result = gate.filterScreen(original)
        assertTrue(result.text.startsWith(original.text))
        assertTrue(result.text.contains("禁止截屏"))
        assertTrue(result.text.contains("tap_xy"))
        assertTrue(result.text.contains("OCR"))
        assertNull(result.image)
        assertNull(result.imageMime)
        assertEquals(original.readPackages, result.readPackages)
        assertEquals(result.text, gate.filterScreen(result).text)
    }


    @Test fun explicitPolicyAndAllAllowedReturnTheSameObject() {
        val gate = SafetyGate({ error("The supplied output policy must not be sampled again") }, PhoneTasks(), { null })
        val original = screen()
        assertSame(original, gate.filterScreen(original, PhonePolicies(denyPackages = emptyList())))
        val textOnly = original.copy(image = null, imageMime = null)
        assertSame(textOnly, gate.filterScreen(textOnly, PhonePolicies(denyPackages = listOf("example.b"))))
        val legacy = original.copy(imageReadPackages = emptySet())
        assertSame(legacy, gate.filterScreen(legacy, PhonePolicies(denyPackages = listOf("example.b"))))
    }

    @Test fun ownAppImageSourceRequiresItsExistingUnlockAndMaskingStillDropsImages() {
        val gate = SafetyGate({ PhonePolicies() }, PhoneTasks(), { null })
        val own = screen().copy(imageReadPackages = setOf(SafetyRules.OWN_PACKAGE))
        assertSame(own, gate.filterScreen(own))
        assertSame(own, gate.filterScreen(own, PhonePolicies()))
        val masked = screen().copy(text = "«银行卡 ****»", imageReadPackages = emptySet())
        val result = gate.filterScreen(masked)
        assertTrue(result.text.startsWith(masked.text))
        assertNull(result.image)
        assertNull(result.imageMime)
    }
}
