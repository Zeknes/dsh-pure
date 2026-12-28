package io.github.ccch1mneyyy.dsh_app.phone.skydive

/**
 * Configuration thresholds for Skydive long-context anchoring, stall detection,
 * and lossless session rollover. Mirrors Freefall's `LongContextConfig` defaults.
 */
data class SkydiveLongContextConfig(
    val enabled: Boolean = true,
    val anchorEveryActions: Long = 12L,
    val anchorIntervalMs: Long = 90_000L,
    val minAnchorGapMs: Long = 20_000L,
    val stallVisualMs: Long = 35_000L,
    val stallActionsWithoutChange: Long = 6L,
    val stallConsecutiveFailures: Int = 3,
    val stallRepeatedKindStreak: Int = 5,
    val rolloverEnabled: Boolean = true,
    val rolloverAfterMs: Long = 600_000L,
    val rolloverAfterActions: Long = 80L,
    val rolloverAfterStallAnchors: Int = 2,
)

/**
 * Structured long-context task ledger for Skydive sessions.
 *
 * Keeps the original [goal] pinned (never evicted), caps secondary lists while folding
 * evicted entries into a bounded [archivedSummary], and renders compact `[Task Anchor]`
 * and `[Session Refreshed]` handoff messages.
 */
class SkydiveTaskLedger(initialGoal: String = "") {
    data class Snapshot(
        val goal: String,
        val phase: String,
        val constraints: List<String>,
        val milestones: List<String>,
        val keyFacts: List<String>,
        val failedApproaches: List<String>,
        val recentActions: List<String>,
        val archivedSummary: String,
        val nextCheck: String,
    )

    private val lock = Any()
    private var goal: String = cleanText(initialGoal, MAX_GOAL_CHARS)
    private var phase: String = ""
    private val constraints = ArrayList<String>()
    private val milestones = ArrayList<String>()
    private val keyFacts = ArrayList<String>()
    private val failedApproaches = ArrayList<String>()
    private val recentActions = ArrayList<String>()
    private var lastActionLabel: String? = null
    private var lastActionCount: Int = 0
    private var archivedSummary: String = ""
    private var nextCheck: String = ""

    fun isEmpty(): Boolean = synchronized(lock) { goal.isBlank() }

    fun resetGoal(newGoal: String) {
        synchronized(lock) {
            goal = cleanText(newGoal, MAX_GOAL_CHARS)
            phase = ""
            constraints.clear()
            milestones.clear()
            keyFacts.clear()
            failedApproaches.clear()
            recentActions.clear()
            lastActionLabel = null
            lastActionCount = 0
            archivedSummary = ""
            nextCheck = ""
        }
    }

    /**
     * Records user input: pins it as [goal] if none is set yet, otherwise appends it
     * as a standing constraint so follow-up user corrections survive long sessions.
     */
    fun ensureGoalOrConstraint(text: String) {
        synchronized(lock) {
            val cleaned = cleanText(text, MAX_GOAL_CHARS)
            if (cleaned.isEmpty()) return
            if (goal.isEmpty()) {
                goal = cleaned
            } else {
                addConstraintLocked(text)
            }
        }
    }

    fun setPhase(value: String) {
        synchronized(lock) {
            val cleaned = cleanText(value, MAX_PHASE_CHARS)
            if (cleaned.isNotEmpty()) {
                phase = cleaned
            }
        }
    }

    fun addConstraint(text: String) {
        synchronized(lock) { addConstraintLocked(text) }
    }

    private fun addConstraintLocked(text: String) {
        val cleaned = cleanText(text, MAX_ITEM_CHARS)
        if (cleaned.isEmpty() || cleaned.equals(goal, ignoreCase = true)) return
        for (oldest in pushUniqueCapped(constraints, cleaned, MAX_CONSTRAINTS)) {
            appendArchiveLocked("Constraint: ", oldest)
        }
    }

    fun recordMilestone(text: String) {
        synchronized(lock) {
            val cleaned = cleanText(text, MAX_ITEM_CHARS)
            if (cleaned.isEmpty()) return
            for (oldest in pushUniqueCapped(milestones, cleaned, MAX_MILESTONES)) {
                appendArchiveLocked("Done: ", oldest)
            }
        }
    }

    fun addKeyFact(text: String) {
        synchronized(lock) {
            val cleaned = cleanText(text, MAX_ITEM_CHARS)
            if (cleaned.isEmpty()) return
            for (oldest in pushUniqueCapped(keyFacts, cleaned, MAX_KEY_FACTS)) {
                appendArchiveLocked("Fact: ", oldest)
            }
        }
    }

    fun recordFailure(text: String) {
        synchronized(lock) {
            val cleaned = cleanText(text, MAX_ITEM_CHARS)
            if (cleaned.isEmpty()) return
            for (oldest in pushUniqueCapped(failedApproaches, cleaned, MAX_FAILED_APPROACHES)) {
                appendArchiveLocked("Avoid: ", oldest)
            }
        }
    }

    /**
     * Records a concise semantic action summary (coalescing consecutive duplicates such as
     * `3x 向下滚动`). Never pass typed passwords or raw user input text here.
     */
    fun recordAction(summary: String) {
        synchronized(lock) {
            val cleaned = cleanText(summary, MAX_ACTION_CHARS)
            if (cleaned.isEmpty()) return
            if (lastActionLabel != null && lastActionLabel.equals(cleaned, ignoreCase = true) && recentActions.isNotEmpty()) {
                lastActionCount += 1
                recentActions[recentActions.lastIndex] = "${lastActionCount}x $cleaned"
                return
            }
            lastActionLabel = cleaned
            lastActionCount = 1
            recentActions.add(cleaned)
            while (recentActions.size > MAX_RECENT_ACTIONS) {
                val evicted = recentActions.removeAt(0)
                appendArchiveLocked("Action: ", evicted)
            }
        }
    }

    fun setNextCheck(text: String) {
        synchronized(lock) {
            val cleaned = cleanText(text, MAX_NEXT_CHECK_CHARS)
            if (cleaned.isNotEmpty()) {
                nextCheck = cleaned
            }
        }
    }

    fun snapshot(): Snapshot = synchronized(lock) {
        Snapshot(
            goal = goal,
            phase = phase,
            constraints = constraints.toList(),
            milestones = milestones.toList(),
            keyFacts = keyFacts.toList(),
            failedApproaches = failedApproaches.toList(),
            recentActions = recentActions.toList(),
            archivedSummary = archivedSummary,
            nextCheck = nextCheck,
        )
    }

    fun toMap(stepCount: Int, stallCount: Int, rolloverCount: Int): Map<String, Any?> {
        val snap = snapshot()
        return linkedMapOf(
            "goal" to snap.goal,
            "phase" to snap.phase,
            "constraints" to snap.constraints,
            "milestones" to snap.milestones,
            "keyFacts" to snap.keyFacts,
            "failedApproaches" to snap.failedApproaches,
            "archivedSummary" to snap.archivedSummary,
            "stepCount" to stepCount,
            "stallCount" to stallCount,
            "rolloverCount" to rolloverCount,
        )
    }

    fun renderAnchor(stallNotice: Boolean = false, topPackage: String? = null): String = synchronized(lock) {
        if (goal.isEmpty()) return@synchronized ""
        val reserve = if (stallNotice) STALL_SUFFIX.length else 0
        val bodyBudget = (MAX_ANCHOR_CHARS - reserve).coerceAtLeast(40)
        val goalCap = bodyBudget.coerceAtMost(180).coerceAtLeast(40)
        val out = StringBuilder("[Task Anchor] Goal: ").append(truncateChars(goal, goalCap))

        fun tryAppend(segment: String) {
            val current = out.length
            val needed = segment.length
            if (current + needed <= bodyBudget) {
                out.append(segment)
            } else if (bodyBudget > current + 16) {
                out.append(truncateChars(segment, bodyBudget - current))
            }
        }

        if (phase.isNotEmpty()) {
            tryAppend(" | Phase: ${truncateChars(phase, 64)}")
        }
        val pkg = topPackage?.trim().orEmpty()
        if (pkg.isNotEmpty()) {
            tryAppend(" | App: ${truncateChars(pkg, 48)}")
        }
        if (constraints.isNotEmpty()) {
            val recent = constraints.takeLast(2).joinToString("; ")
            tryAppend(" | Constraints: ${truncateChars(recent, 90)}")
        }
        if (milestones.isNotEmpty()) {
            val recent = milestones.takeLast(3).joinToString("; ")
            tryAppend(" | Done: ${truncateChars(recent, 110)}")
        }
        if (nextCheck.isNotEmpty()) {
            tryAppend(" | Next: ${truncateChars(nextCheck, 80)}")
        }
        if (failedApproaches.isNotEmpty()) {
            val recent = failedApproaches.takeLast(2).joinToString("; ")
            tryAppend(" | Avoid: ${truncateChars(recent, 80)}")
        }
        if (stallNotice) {
            out.append(STALL_SUFFIX)
        }
        truncateChars(out.toString(), MAX_ANCHOR_CHARS)
    }

    fun renderRolloverHandoff(topPackage: String? = null): String = synchronized(lock) {
        if (goal.isEmpty()) return@synchronized ""
        val bodyBudget = MAX_HANDOFF_CHARS - HANDOFF_TAIL.length
        val parts = ArrayList<String>()
        parts += "[Session Refreshed] Continue task. Goal: ${truncateChars(goal, 240)}."
        if (constraints.isNotEmpty()) {
            parts += "Constraints: ${truncateChars(constraints.joinToString("; "), 200)}."
        }
        if (phase.isNotEmpty()) {
            parts += "Phase: ${truncateChars(phase, 80)}."
        }
        val pkg = topPackage?.trim().orEmpty()
        if (pkg.isNotEmpty()) {
            parts += "Current app: ${truncateChars(pkg, 64)}."
        }
        if (archivedSummary.isNotEmpty() || milestones.isNotEmpty()) {
            val done = buildList {
                if (archivedSummary.isNotEmpty()) add(archivedSummary)
                addAll(milestones)
            }
            parts += "Completed: ${truncateChars(done.joinToString("; "), 280)}."
        }
        if (keyFacts.isNotEmpty()) {
            parts += "Key facts: ${truncateChars(keyFacts.joinToString("; "), 180)}."
        }
        if (recentActions.isNotEmpty()) {
            parts += "Recent actions: ${truncateChars(recentActions.joinToString("; "), 180)}."
        }
        if (failedApproaches.isNotEmpty()) {
            parts += "Avoid: ${truncateChars(failedApproaches.joinToString("; "), 180)}."
        }
        if (nextCheck.isNotEmpty()) {
            parts += "Next: ${truncateChars(nextCheck, 120)}."
        }
        val body = truncateChars(parts.joinToString(" "), bodyBudget)
        "$body$HANDOFF_TAIL"
    }

    private fun appendArchiveLocked(prefix: String, item: String) {
        val entry = "$prefix$item"
        archivedSummary = if (archivedSummary.isEmpty()) entry else "$archivedSummary; $entry"
        if (archivedSummary.length > MAX_ARCHIVED_SUMMARY_CHARS) {
            val drop = archivedSummary.length - (MAX_ARCHIVED_SUMMARY_CHARS - 3)
            val tail = archivedSummary.substring(drop.coerceAtMost(archivedSummary.length))
            val sep = tail.indexOf("; ")
            val trimmed = if (sep >= 0) tail.substring(sep + 2) else tail.trimStart()
            archivedSummary = "...$trimmed"
            if (archivedSummary.length > MAX_ARCHIVED_SUMMARY_CHARS) {
                archivedSummary = truncateChars(archivedSummary, MAX_ARCHIVED_SUMMARY_CHARS)
            }
        }
    }

    companion object {
        const val MAX_GOAL_CHARS = 400
        const val MAX_CONSTRAINTS = 8
        const val MAX_MILESTONES = 12
        const val MAX_KEY_FACTS = 10
        const val MAX_FAILED_APPROACHES = 8
        const val MAX_RECENT_ACTIONS = 8
        const val MAX_ARCHIVED_SUMMARY_CHARS = 600
        const val MAX_ANCHOR_CHARS = 500
        const val MAX_HANDOFF_CHARS = 1600
        const val MAX_ITEM_CHARS = 200
        private const val MAX_PHASE_CHARS = 120
        private const val MAX_ACTION_CHARS = 96
        private const val MAX_NEXT_CHECK_CHARS = 160

        private const val STALL_SUFFIX =
            " | Stall detected: screen looks unchanged or actions are repeating. Re-read the live screen and try a different approach."
        private const val HANDOFF_TAIL = " Resume from current screen."

        internal fun cleanText(text: String, maxChars: Int): String {
            val collapsed = text.trim().replace(Regex("\\s+"), " ")
            return truncateChars(collapsed, maxChars)
        }

        internal fun truncateChars(text: String, maxChars: Int): String {
            if (maxChars <= 0) return ""
            if (text.length <= maxChars) return text
            if (maxChars <= 3) return text.substring(0, maxChars)
            var cut = maxChars - 3
            if (cut > 0 && Character.isHighSurrogate(text[cut - 1])) {
                cut -= 1
            }
            return text.substring(0, cut) + "..."
        }

        private fun pushUniqueCapped(list: MutableList<String>, item: String, maxLen: Int): List<String> {
            if (item.isEmpty() || list.any { it.equals(item, ignoreCase = true) }) {
                return emptyList()
            }
            list.add(item)
            val evicted = ArrayList<String>()
            while (list.size > maxLen) {
                evicted.add(list.removeAt(0))
            }
            return evicted
        }
    }
}

/**
 * Four-dimensional activity & stall watchdog governing periodic `[Task Anchor]` injection
 * and proactive lossless session rollover.
 */
class SkydiveActivityWatchdog(
    private val config: SkydiveLongContextConfig = SkydiveLongContextConfig(),
) {
    enum class AnchorDecision {
        PERIODIC,
        STALL,
    }

    data class Snapshot(
        val active: Boolean,
        val elapsedMs: Long,
        val totalActions: Long,
        val screenUnchangedMs: Long,
        val actionsSinceVisualChange: Long,
        val consecutiveFailures: Int,
        val repeatedKindStreak: Int,
        val stallDetected: Boolean,
        val stallCount: Int,
        val rolloverCount: Int,
    )

    private val lock = Any()
    private var active: Boolean = false
    private var activatedAtMs: Long? = null
    private var lastActionAtMs: Long? = null
    private var lastVisualChangeMs: Long? = null
    private var lastAnchorAtMs: Long? = null
    private var totalActions: Long = 0L
    private var actionsSinceAnchor: Long = 0L
    private var actionsSinceVisualChange: Long = 0L
    private var consecutiveFailures: Int = 0
    private var lastCommandKind: String? = null
    private var repeatedKindStreak: Int = 0
    private var stallAnchorsWithoutVisualChange: Int = 0
    private var stallCount: Int = 0
    private var rolloverCount: Int = 0

    fun activate(nowMs: Long) {
        synchronized(lock) {
            active = true
            activatedAtMs = nowMs
            lastActionAtMs = null
            lastVisualChangeMs = nowMs
            lastAnchorAtMs = null
            totalActions = 0L
            actionsSinceAnchor = 0L
            actionsSinceVisualChange = 0L
            consecutiveFailures = 0
            lastCommandKind = null
            repeatedKindStreak = 0
            stallAnchorsWithoutVisualChange = 0
        }
    }

    fun deactivate() {
        synchronized(lock) {
            active = false
        }
    }

    fun isActive(): Boolean = synchronized(lock) { active }

    fun onScreenChanged(nowMs: Long) {
        synchronized(lock) {
            lastVisualChangeMs = nowMs
            actionsSinceVisualChange = 0L
            stallAnchorsWithoutVisualChange = 0
        }
    }

    fun onCommand(kind: String, succeeded: Boolean, nowMs: Long) {
        synchronized(lock) {
            if (!active || kind in IGNORED_KINDS) return
            if (activatedAtMs == null) activatedAtMs = nowMs
            lastActionAtMs = nowMs
            if (lastVisualChangeMs == null) lastVisualChangeMs = nowMs
            totalActions += 1L
            actionsSinceAnchor += 1L
            actionsSinceVisualChange += 1L
            if (succeeded) {
                consecutiveFailures = 0
            } else {
                consecutiveFailures += 1
            }
            if (lastCommandKind == kind) {
                repeatedKindStreak += 1
            } else {
                lastCommandKind = kind
                repeatedKindStreak = 1
            }
        }
    }

    fun onAnchorSent(stallTriggered: Boolean, nowMs: Long) {
        synchronized(lock) {
            lastAnchorAtMs = nowMs
            actionsSinceAnchor = 0L
            if (stallTriggered) {
                stallAnchorsWithoutVisualChange += 1
                stallCount += 1
            }
        }
    }

    fun onRolloverCompleted(nowMs: Long) {
        synchronized(lock) {
            rolloverCount += 1
            activatedAtMs = nowMs
            lastActionAtMs = null
            lastVisualChangeMs = nowMs
            lastAnchorAtMs = nowMs
            totalActions = 0L
            actionsSinceAnchor = 0L
            actionsSinceVisualChange = 0L
            consecutiveFailures = 0
            lastCommandKind = null
            repeatedKindStreak = 0
            stallAnchorsWithoutVisualChange = 0
        }
    }

    fun isStalled(nowMs: Long): Boolean = synchronized(lock) { isStalledLocked(nowMs) }

    private fun isStalledLocked(nowMs: Long): Boolean {
        if (!active) return false
        val unchangedMs = lastVisualChangeMs?.let { (nowMs - it).coerceAtLeast(0L) } ?: 0L
        val failureStall = config.stallConsecutiveFailures > 0 &&
            consecutiveFailures >= config.stallConsecutiveFailures
        val actionVisualStall = config.stallActionsWithoutChange > 0 &&
            actionsSinceVisualChange >= config.stallActionsWithoutChange
        val timeVisualStall = config.stallVisualMs > 0L &&
            actionsSinceVisualChange >= 2L &&
            unchangedMs >= config.stallVisualMs
        val repeatStall = config.stallRepeatedKindStreak > 0 &&
            repeatedKindStreak >= config.stallRepeatedKindStreak &&
            actionsSinceVisualChange >= 3L
        return failureStall || actionVisualStall || timeVisualStall || repeatStall
    }

    fun shouldAnchor(nowMs: Long): AnchorDecision? = synchronized(lock) {
        if (!config.enabled || !active) return@synchronized null
        val lastAnchor = lastAnchorAtMs
        if (lastAnchor != null && (nowMs - lastAnchor).coerceAtLeast(0L) < config.minAnchorGapMs) {
            return@synchronized null
        }
        if (isStalledLocked(nowMs)) {
            return@synchronized AnchorDecision.STALL
        }
        if (config.anchorEveryActions > 0L && actionsSinceAnchor >= config.anchorEveryActions) {
            return@synchronized AnchorDecision.PERIODIC
        }
        val sinceAnchor = (lastAnchor ?: activatedAtMs)?.let { (nowMs - it).coerceAtLeast(0L) } ?: 0L
        if (config.anchorIntervalMs > 0L &&
            totalActions >= 5L &&
            actionsSinceAnchor >= 1L &&
            sinceAnchor >= config.anchorIntervalMs
        ) {
            return@synchronized AnchorDecision.PERIODIC
        }
        null
    }

    fun shouldRollover(nowMs: Long): String? = synchronized(lock) {
        if (!config.enabled || !config.rolloverEnabled || !active) return@synchronized null
        val elapsedMs = activatedAtMs?.let { (nowMs - it).coerceAtLeast(0L) } ?: 0L
        val recentWindowMs = config.rolloverAfterMs.coerceAtMost(180_000L)
        val recentlyActive = totalActions >= 5L &&
            lastActionAtMs != null &&
            (nowMs - lastActionAtMs!!).coerceAtLeast(0L) < recentWindowMs
        val timeDue = config.rolloverAfterMs > 0L && elapsedMs >= config.rolloverAfterMs && recentlyActive
        val actionsDue = config.rolloverAfterActions > 0L && totalActions >= config.rolloverAfterActions
        val stallDue = config.rolloverAfterStallAnchors > 0 &&
            stallAnchorsWithoutVisualChange >= config.rolloverAfterStallAnchors
        when {
            stallDue -> "stall_rollover(stall_anchors=$stallAnchorsWithoutVisualChange, actions=$totalActions)"
            actionsDue -> "action_rollover(actions=$totalActions, elapsed=${elapsedMs / 1000}s)"
            timeDue -> "time_rollover(elapsed=${elapsedMs / 1000}s, actions=$totalActions)"
            else -> null
        }
    }

    fun snapshot(nowMs: Long): Snapshot = synchronized(lock) {
        val elapsedMs = activatedAtMs?.let { (nowMs - it).coerceAtLeast(0L) } ?: 0L
        val unchangedMs = lastVisualChangeMs?.let { (nowMs - it).coerceAtLeast(0L) } ?: 0L
        Snapshot(
            active = active,
            elapsedMs = elapsedMs,
            totalActions = totalActions,
            screenUnchangedMs = unchangedMs,
            actionsSinceVisualChange = actionsSinceVisualChange,
            consecutiveFailures = consecutiveFailures,
            repeatedKindStreak = repeatedKindStreak,
            stallDetected = isStalledLocked(nowMs),
            stallCount = stallCount,
            rolloverCount = rolloverCount,
        )
    }

    companion object {
        private val IGNORED_KINDS = setOf(
            "computer.wait",
            "computer.sleep",
            "computer.stop",
            "hangup",
            "computer.confirm",
            "confirm",
            "confirm.cancel",
        )
    }
}

/**
 * Lightweight, zero-decode visual change heuristic over encoded H.264 frame sizes.
 *
 * Ignores codec config packets and IDR keyframes (which are periodically forced even on
 * static screens) and flags a visual change when a P-frame spikes sharply above the
 * rolling quiet-screen baseline. Debounced to prevent noisy triggers.
 */
internal class SkydiveVideoChangeDetector(
    private val minSignalIntervalMs: Long = 1_000L,
    private val minSpikeBytes: Int = 12_000,
    private val spikeMultiplier: Int = 3,
) {
    private val lock = Any()
    private var quietBaselineBytes: Double = 0.0
    private var quietSamples: Int = 0
    private var lastSignalMs: Long = Long.MIN_VALUE

    fun observeFrame(sizeBytes: Int, isKeyFrame: Boolean, isConfig: Boolean, nowMs: Long): Boolean = synchronized(lock) {
        if (isConfig || isKeyFrame || sizeBytes <= 0) return@synchronized false
        if (quietSamples < 3) {
            quietBaselineBytes = if (quietSamples == 0) {
                sizeBytes.toDouble()
            } else {
                (quietBaselineBytes * quietSamples + sizeBytes) / (quietSamples + 1)
            }
            quietSamples += 1
            return@synchronized false
        }
        val threshold = maxOf(minSpikeBytes, (quietBaselineBytes * spikeMultiplier).toInt())
        if (sizeBytes >= threshold) {
            if (lastSignalMs == Long.MIN_VALUE || (nowMs - lastSignalMs) >= minSignalIntervalMs) {
                lastSignalMs = nowMs
                return@synchronized true
            }
            return@synchronized false
        }
        // Smoothly track quiet-screen P-frame size.
        quietBaselineBytes = quietBaselineBytes * 0.8 + sizeBytes * 0.2
        false
    }

    fun reset() {
        synchronized(lock) {
            quietBaselineBytes = 0.0
            quietSamples = 0
            lastSignalMs = Long.MIN_VALUE
        }
    }
}

/**
 * Decides what initial or rollover handoff message to send whenever a Skydive transport
 * receives `session.created`, preventing reconnect/rollover amnesia.
 */
internal object SkydivePostConnectPlanner {
    data class Decision(
        val isRolloverHandoff: Boolean,
        val rawMessage: String,
        val hintQuery: String,
    )

    fun plan(
        initialPrompt: String,
        once: Boolean,
        initialPromptAlreadySent: Boolean,
        isReconnectOrRollover: Boolean,
        ledger: SkydiveTaskLedger,
        topPackage: String?,
    ): Decision? {
        if (isReconnectOrRollover || initialPromptAlreadySent) {
            if (ledger.isEmpty()) {
                val trimmed = initialPrompt.trim()
                if (trimmed.isEmpty()) return null
                ledger.ensureGoalOrConstraint(trimmed)
            }
            val handoff = ledger.renderRolloverHandoff(topPackage = topPackage)
            if (handoff.isEmpty()) return null
            return Decision(
                isRolloverHandoff = true,
                rawMessage = handoff,
                hintQuery = ledger.snapshot().goal,
            )
        }
        val trimmed = initialPrompt.trim()
        if (trimmed.isEmpty()) return null
        ledger.ensureGoalOrConstraint(trimmed)
        val prompt = if (once) SkydiveTaskReport.prompt(trimmed) else trimmed
        return Decision(
            isRolloverHandoff = false,
            rawMessage = prompt,
            hintQuery = trimmed,
        )
    }
}
