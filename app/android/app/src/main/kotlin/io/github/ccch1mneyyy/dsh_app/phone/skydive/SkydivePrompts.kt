package io.github.ccch1mneyyy.dsh_app.phone.skydive

/**
 * Builds the `session.context` prompt sent during Skydive handshake so the model
 * understands the Android screen geometry, touch/key mapping, virtual-display behavior,
 * and long-context `[Task Anchor]` / `[Session Refreshed]` messages.
 */
internal object SkydivePrompts {
    const val MAX_CONTEXT_BYTES = 64 * 1024

    private const val ANDROID_BASE =
        "You are controlling an Android phone screen shown as live video ({width} by {height} image pixels). " +
            "Skydive has no built-in Android profile and its defaults describe macOS; this device is an Android phone, " +
            "not a Mac — it has no menu bar, Dock, Spotlight, or physical mouse. Follow these instructions wherever they differ. " +
            "A left click taps, a right click long-presses, dragging swipes, Escape goes back, Home goes to the launcher, " +
            "and the scroll wheel scrolls under the pointer. Use computer.text for typing and Enter to submit. " +
            "Wait for the screen to update after each action and verify the actual live screen before treating any step as done."

    private const val MODE_INTERACTIVE =
        "The user can speak when the microphone is on or type instructions at any time. " +
            "Complete the user's request, report visible results concisely, and keep the session open until the user stops or asks to hangup."

    private const val MODE_ONCE =
        "This is a single-shot task. Complete the goal accurately, verify the final live screen, " +
            "leave a concise factual summary via a label/caption (including results found or blockers), and stop once done. " +
            "Do not repeat irreversible submissions just to re-verify."

    private const val VIRTUAL_DISPLAY =
        "You are operating an offscreen Android virtual display with access to installed apps. " +
            "Virtual displays do not have a top notification shade."

    private const val MAIN_DISPLAY =
        "You are operating the phone's main screen. Ignore any small DSH floating indicator or overlay pill on screen."

    private const val LONG_CONTEXT_CONTRACT =
        "Messages starting with '[Task Anchor]' are authoritative reminders of your active Goal, Phase, Constraints, " +
            "completed milestones, and failed approaches to avoid; always re-align to the Goal and avoid repeating failed actions. " +
            "If a '[Task Anchor]' reports a stall, re-read the live screen carefully and try a different approach. " +
            "Messages starting with '[Session Refreshed]' mean the transport was seamlessly refreshed with a clean context; " +
            "do not restart finished work — continue directly from the current live screen."

    fun buildSessionContext(
        width: Int,
        height: Int,
        virtualDisplay: Boolean,
        once: Boolean,
        voiceEnabled: Boolean,
        drawingEnabled: Boolean,
        customSystemPrompt: String? = null,
    ): String {
        val parts = ArrayList<String>()
        parts += ANDROID_BASE
            .replace("{width}", width.coerceAtLeast(1).toString())
            .replace("{height}", height.coerceAtLeast(1).toString())
        parts += if (virtualDisplay) VIRTUAL_DISPLAY else MAIN_DISPLAY
        parts += if (once) MODE_ONCE else MODE_INTERACTIVE
        if (!voiceEnabled && !once) {
            parts += "Voice audio is disabled; communicate through on-screen captions/labels and actions."
        }
        if (drawingEnabled) {
            parts += "Use labels or computer.ink (tool text1) for concise status updates and answers."
        }
        parts += LONG_CONTEXT_CONTRACT
        val custom = customSystemPrompt?.trim().orEmpty()
        if (custom.isNotEmpty()) {
            parts += "Standing instructions from the user:\n$custom"
        }
        return boundUtf8(parts.joinToString("\n"), MAX_CONTEXT_BYTES)
    }

    internal fun boundUtf8(text: String, maxBytes: Int): String {
        val bytes = text.toByteArray(Charsets.UTF_8)
        if (bytes.size <= maxBytes) return text
        var end = text.length.coerceAtMost(maxBytes)
        while (end > 0 && text.substring(0, end).toByteArray(Charsets.UTF_8).size > maxBytes) {
            end -= 1
            if (end > 0 && Character.isHighSurrogate(text[end - 1])) {
                end -= 1
            }
        }
        return text.substring(0, end)
    }
}
