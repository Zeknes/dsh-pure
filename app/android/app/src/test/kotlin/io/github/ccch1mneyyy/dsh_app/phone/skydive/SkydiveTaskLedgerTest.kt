package io.github.ccch1mneyyy.dsh_app.phone.skydive

import org.junit.Assert.*
import org.junit.Test

class SkydiveTaskLedgerTest {

    @Test fun goalIsNeverEvictedAndOverflowFoldsIntoBoundedArchivedSummary() {
        val ledger = SkydiveTaskLedger("Export monthly report and verify total")
        ledger.setPhase("Collecting report rows")
        for (i in 1..12) {
            ledger.addConstraint("Constraint rule #$i")
        }
        // Duplicate constraint (case-insensitive) and goal echo are ignored.
        ledger.addConstraint("constraint rule #12")
        ledger.addConstraint("Export monthly report and verify total")

        for (i in 1..20) {
            ledger.recordMilestone("Finished detailed milestone step #$i with verification output")
        }
        for (i in 1..14) {
            ledger.addKeyFact("Verified key fact #$i = value_$i")
        }
        for (i in 1..12) {
            ledger.recordFailure("Failed approach #$i (timeout)")
        }
        ledger.recordAction("scroll(dx=0, dy=300)")
        ledger.recordAction("scroll(dx=0, dy=300)")
        ledger.recordAction("scroll(dx=0, dy=300)")
        for (i in 1..10) {
            ledger.recordAction("click(left, $i, 100)")
        }

        val snap = ledger.snapshot()
        assertEquals("Export monthly report and verify total", snap.goal)
        assertEquals("Collecting report rows", snap.phase)
        assertEquals(SkydiveTaskLedger.MAX_CONSTRAINTS, snap.constraints.size)
        assertEquals("Constraint rule #5", snap.constraints.first())
        assertEquals(SkydiveTaskLedger.MAX_MILESTONES, snap.milestones.size)
        assertEquals(SkydiveTaskLedger.MAX_KEY_FACTS, snap.keyFacts.size)
        assertEquals(SkydiveTaskLedger.MAX_FAILED_APPROACHES, snap.failedApproaches.size)
        assertEquals(SkydiveTaskLedger.MAX_RECENT_ACTIONS, snap.recentActions.size)
        assertTrue(snap.archivedSummary.isNotEmpty())
        assertTrue(
            "archivedSummary exceeded limit: ${snap.archivedSummary.length}",
            snap.archivedSummary.length <= SkydiveTaskLedger.MAX_ARCHIVED_SUMMARY_CHARS,
        )
        assertTrue(snap.archivedSummary.contains("3x scroll(dx=0, dy=300)"))
    }

    @Test fun renderAnchorAndRolloverHandoffStayWithinLimitsAndIncludeRecoveryHint() {
        val ledger = SkydiveTaskLedger("Buy train ticket from Shanghai to Beijing tomorrow morning")
        ledger.setPhase("Selecting seat class")
        ledger.addConstraint("Prefer window seat")
        ledger.addConstraint("Departure before 10:00")
        ledger.recordMilestone("Opened 12306 app")
        ledger.recordMilestone("Searched G2 train")
        ledger.addKeyFact("Train G2 departs 09:00")
        ledger.recordAction("click(left, 500, 800)")
        ledger.recordFailure("click(left, 100, 100) (not_found)")
        ledger.setNextCheck("Confirm passenger list")

        val periodic = ledger.renderAnchor(stallNotice = false, topPackage = "com.MobileTicket")
        assertTrue(periodic.startsWith("[Task Anchor] Goal: Buy train ticket"))
        assertTrue(periodic.contains("Phase: Selecting seat class"))
        assertTrue(periodic.contains("App: com.MobileTicket"))
        assertFalse(periodic.contains("Stall detected:"))
        assertTrue(periodic.length <= SkydiveTaskLedger.MAX_ANCHOR_CHARS)

        val stalled = ledger.renderAnchor(stallNotice = true, topPackage = "com.MobileTicket")
        assertTrue(stalled.contains("Stall detected:"))
        assertTrue(stalled.length <= SkydiveTaskLedger.MAX_ANCHOR_CHARS)

        val handoff = ledger.renderRolloverHandoff(topPackage = "com.MobileTicket")
        assertTrue(handoff.startsWith("[Session Refreshed] Continue task. Goal: Buy train ticket"))
        assertTrue(handoff.contains("Constraints: Prefer window seat; Departure before 10:00."))
        assertTrue(handoff.contains("Current app: com.MobileTicket."))
        assertTrue(handoff.contains("Completed:"))
        assertTrue(handoff.contains("Key facts: Train G2 departs 09:00."))
        assertTrue(handoff.contains("Avoid: click(left, 100, 100) (not_found)."))
        assertTrue(handoff.endsWith("Resume from current screen."))
        assertTrue(handoff.length <= SkydiveTaskLedger.MAX_HANDOFF_CHARS)

        val map = ledger.toMap(stepCount = 14, stallCount = 2, rolloverCount = 1)
        assertEquals(
            setOf(
                "goal",
                "phase",
                "constraints",
                "milestones",
                "keyFacts",
                "failedApproaches",
                "archivedSummary",
                "stepCount",
                "stallCount",
                "rolloverCount",
            ),
            map.keys,
        )
        assertEquals(14, map["stepCount"])
        assertEquals(2, map["stallCount"])
        assertEquals(1, map["rolloverCount"])
    }

    @Test fun watchdogDetectsAllFourStallDimensionsAndRespectsAnchorGap() {
        val cfg = SkydiveLongContextConfig()

        // 1. Consecutive failures >= 3
        val wdFail = SkydiveActivityWatchdog(cfg)
        wdFail.activate(1_000L)
        wdFail.onCommand("computer.click", succeeded = false, nowMs = 2_000L)
        wdFail.onCommand("computer.click", succeeded = false, nowMs = 3_000L)
        assertFalse(wdFail.isStalled(3_000L))
        wdFail.onCommand("computer.click", succeeded = false, nowMs = 4_000L)
        assertTrue(wdFail.isStalled(4_000L))
        assertEquals(SkydiveActivityWatchdog.AnchorDecision.STALL, wdFail.shouldAnchor(4_000L))
        wdFail.onAnchorSent(stallTriggered = true, nowMs = 4_000L)
        // Min anchor gap (20s) suppresses immediate re-anchor.
        assertNull(wdFail.shouldAnchor(23_999L))
        assertEquals(SkydiveActivityWatchdog.AnchorDecision.STALL, wdFail.shouldAnchor(24_000L))

        // 2. Actions without visual change >= 6 (ignored wait/sleep do not count)
        val wdNoChange = SkydiveActivityWatchdog(cfg)
        wdNoChange.activate(1_000L)
        repeat(5) { idx ->
            wdNoChange.onCommand("computer.sleep", succeeded = true, nowMs = 2_000L + idx * 100L)
            wdNoChange.onCommand(if (idx % 2 == 0) "computer.click" else "computer.scroll", succeeded = true, nowMs = 3_000L + idx * 100L)
        }
        assertFalse(wdNoChange.isStalled(4_000L))
        wdNoChange.onCommand("computer.click", succeeded = true, nowMs = 5_000L)
        assertTrue(wdNoChange.isStalled(5_000L))
        wdNoChange.onScreenChanged(5_100L)
        assertFalse(wdNoChange.isStalled(5_100L))

        // 3. Visual unchanged >= 35s with >= 2 actions
        val wdTime = SkydiveActivityWatchdog(cfg)
        wdTime.activate(10_000L)
        wdTime.onCommand("computer.click", succeeded = true, nowMs = 15_000L)
        wdTime.onCommand("computer.scroll", succeeded = true, nowMs = 20_000L)
        assertFalse(wdTime.isStalled(44_999L))
        assertTrue(wdTime.isStalled(45_000L))

        // 4. Repeated command kind streak >= 5 with >= 3 actions without visual change
        val wdRepeat = SkydiveActivityWatchdog(cfg)
        wdRepeat.activate(1_000L)
        repeat(4) { idx ->
            wdRepeat.onCommand("computer.scroll", succeeded = true, nowMs = 2_000L + idx * 500L)
        }
        assertFalse(wdRepeat.isStalled(4_000L))
        wdRepeat.onCommand("computer.scroll", succeeded = true, nowMs = 4_500L)
        assertTrue(wdRepeat.isStalled(4_500L))

        // 5. Periodic anchor after 12 actions when screen keeps changing
        val wdPeriodic = SkydiveActivityWatchdog(cfg)
        wdPeriodic.activate(1_000L)
        repeat(12) { idx ->
            val t = 2_000L + idx * 1_000L
            wdPeriodic.onCommand("computer.click", succeeded = true, nowMs = t)
            wdPeriodic.onScreenChanged(t + 100L)
        }
        assertEquals(SkydiveActivityWatchdog.AnchorDecision.PERIODIC, wdPeriodic.shouldAnchor(14_000L))
    }

    @Test fun watchdogTriggersRolloverByTimeActionsOrRepeatedStallAnchors() {
        val cfg = SkydiveLongContextConfig()

        // By repeated stall anchors (>= 2)
        val wdStall = SkydiveActivityWatchdog(cfg)
        wdStall.activate(1_000L)
        repeat(3) { wdStall.onCommand("computer.click", succeeded = false, nowMs = 2_000L + it * 100L) }
        wdStall.onAnchorSent(stallTriggered = true, nowMs = 3_000L)
        assertNull(wdStall.shouldRollover(4_000L))
        wdStall.onAnchorSent(stallTriggered = true, nowMs = 25_000L)
        assertNotNull(wdStall.shouldRollover(25_000L))
        wdStall.onRolloverCompleted(26_000L)
        assertEquals(1, wdStall.snapshot(26_000L).rolloverCount)
        assertNull(wdStall.shouldRollover(26_500L))

        // By action count (>= 80)
        val wdActions = SkydiveActivityWatchdog(cfg)
        wdActions.activate(1_000L)
        repeat(79) { idx ->
            val t = 2_000L + idx * 500L
            wdActions.onCommand("computer.click", succeeded = true, nowMs = t)
            wdActions.onScreenChanged(t + 50L)
        }
        assertNull(wdActions.shouldRollover(50_000L))
        wdActions.onCommand("computer.click", succeeded = true, nowMs = 50_500L)
        assertNotNull(wdActions.shouldRollover(50_500L))

        // By elapsed time (>= 600s) when recently active
        val wdTime = SkydiveActivityWatchdog(cfg)
        wdTime.activate(0L)
        repeat(5) { idx ->
            val t = 550_000L + idx * 1_000L
            wdTime.onCommand("computer.click", succeeded = true, nowMs = t)
            wdTime.onScreenChanged(t + 50L)
        }
        assertNull(wdTime.shouldRollover(599_999L))
        assertNotNull(wdTime.shouldRollover(600_000L))
    }

    @Test fun videoChangeDetectorIgnoresIdrAndConfigButDetectsPFrameSpikes() {
        val detector = SkydiveVideoChangeDetector(minSignalIntervalMs = 1_000L, minSpikeBytes = 10_000, spikeMultiplier = 3)
        // Config & forced IDR keyframes must never trigger visual-change signals.
        assertFalse(detector.observeFrame(sizeBytes = 80_000, isKeyFrame = false, isConfig = true, nowMs = 100L))
        assertFalse(detector.observeFrame(sizeBytes = 120_000, isKeyFrame = true, isConfig = false, nowMs = 200L))

        // Quiet baseline P-frames.
        assertFalse(detector.observeFrame(sizeBytes = 1_200, isKeyFrame = false, isConfig = false, nowMs = 300L))
        assertFalse(detector.observeFrame(sizeBytes = 1_100, isKeyFrame = false, isConfig = false, nowMs = 400L))
        assertFalse(detector.observeFrame(sizeBytes = 1_300, isKeyFrame = false, isConfig = false, nowMs = 500L))
        assertFalse(detector.observeFrame(sizeBytes = 2_000, isKeyFrame = false, isConfig = false, nowMs = 600L))

        // Real UI transition produces large P-frame -> detected once, then debounced for 1s.
        assertTrue(detector.observeFrame(sizeBytes = 18_000, isKeyFrame = false, isConfig = false, nowMs = 1_000L))
        assertFalse(detector.observeFrame(sizeBytes = 22_000, isKeyFrame = false, isConfig = false, nowMs = 1_500L))
        assertTrue(detector.observeFrame(sizeBytes = 22_000, isKeyFrame = false, isConfig = false, nowMs = 2_000L))
    }

    @Test fun postConnectPlannerAlwaysDeliversRolloverHandoffAfterReconnect() {
        val ledger = SkydiveTaskLedger("Check battery health in Settings")
        val first = SkydivePostConnectPlanner.plan(
            initialPrompt = "Check battery health in Settings",
            once = true,
            initialPromptAlreadySent = false,
            isReconnectOrRollover = false,
            ledger = ledger,
            topPackage = "com.android.settings",
        )
        assertNotNull(first)
        assertFalse(first!!.isRolloverHandoff)
        assertTrue(first.rawMessage.contains("Check battery health in Settings"))
        assertTrue(first.rawMessage.contains("Android 手机"))

        // Simulate mid-task progress before network drop or session_expired.
        ledger.addConstraint("Ignore power saver popup")
        ledger.recordMilestone("Opened Settings")
        ledger.recordFailure("click(left, 20, 20) (not_found)")

        // Reconnect after drop: initialPromptAlreadySent is true -> MUST emit lossless handoff instead of skipping.
        val afterReconnect = SkydivePostConnectPlanner.plan(
            initialPrompt = "Check battery health in Settings",
            once = false,
            initialPromptAlreadySent = true,
            isReconnectOrRollover = true,
            ledger = ledger,
            topPackage = "com.android.settings",
        )
        assertNotNull(afterReconnect)
        assertTrue(afterReconnect!!.isRolloverHandoff)
        assertTrue(afterReconnect.rawMessage.startsWith("[Session Refreshed] Continue task. Goal: Check battery health in Settings"))
        assertTrue(afterReconnect.rawMessage.contains("Ignore power saver popup"))
        assertTrue(afterReconnect.rawMessage.contains("Opened Settings"))
        assertTrue(afterReconnect.rawMessage.contains("com.android.settings"))
        assertTrue(afterReconnect.rawMessage.contains("Avoid: click(left, 20, 20) (not_found)"))
    }

    @Test fun promptsBuildAndroidContextWithLongContextContractAndCustomSystemPrompt() {
        val ctx = SkydivePrompts.buildSessionContext(
            width = 540,
            height = 1200,
            virtualDisplay = true,
            once = false,
            voiceEnabled = true,
            drawingEnabled = true,
            customSystemPrompt = "Always confirm prices in CNY.",
        )
        assertTrue(ctx.contains("540 by 1200"))
        assertTrue(ctx.contains("Android phone"))
        assertTrue(ctx.contains("virtual display"))
        assertTrue(ctx.contains("[Task Anchor]"))
        assertTrue(ctx.contains("[Session Refreshed]"))
        assertTrue(ctx.contains("Always confirm prices in CNY."))

        val capped = SkydivePrompts.buildSessionContext(
            width = 540,
            height = 1200,
            virtualDisplay = false,
            once = true,
            voiceEnabled = false,
            drawingEnabled = false,
            customSystemPrompt = "中".repeat(30_000),
        )
        assertTrue(capped.toByteArray(Charsets.UTF_8).size <= SkydivePrompts.MAX_CONTEXT_BYTES)
    }
}
