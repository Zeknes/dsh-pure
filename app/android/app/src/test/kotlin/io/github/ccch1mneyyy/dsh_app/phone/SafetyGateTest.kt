package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.Assert.*
import org.junit.Test

class SafetyGateTest {
    private fun target(label: String = "打开", password: Boolean = false, secret: Boolean = false) =
        TargetInfo("s1", 1, "按钮", label, "example.app", "Example", password, secret, password || secret)

    @Test fun aNewNativeAdmissionCannotClearAnotherTasksUncertainWrite() {
        val tasks = PhoneTasks()
        tasks.begin()
        val first = checkNotNull(tasks.activeOwner())
        val firstWrite = tasks.operatorRetry(first)
        assertFalse(firstWrite.needsConfirmation("app", "发送"))
        firstWrite.enterDriver()
        firstWrite.conclude(verified = false, uncertain = true)
        assertTrue(tasks.operatorRetry(first).needsConfirmation("app", "发送"))
        tasks.finish()
        tasks.begin()
        val second = checkNotNull(tasks.activeOwner())
        val secondWrite = tasks.operatorRetry(second)
        assertFalse(secondWrite.needsConfirmation("app", "发送"))
        secondWrite.enterDriver()
        secondWrite.conclude(verified = false, uncertain = true)
        firstWrite.conclude(verified = true, uncertain = false)
        assertTrue(tasks.operatorRetry(second).needsConfirmation("app", "发送"))
        secondWrite.conclude(verified = true, uncertain = false)
        assertFalse(tasks.operatorRetry(second).needsConfirmation("app", "发送"))
    }

    @Test fun aDriverPreflightCannotReserveOrEraseAMatchedEarlierWrite() {
        val tasks = PhoneTasks().apply { begin() }
        val owner = checkNotNull(tasks.activeOwner())
        fun refused() {
            val write = tasks.operatorRetry(owner)
            write.needsConfirmation("app", "发送")
            write.enterDriver()
            write.driverReturned(ActionResult(false, "changed target", targetMatchRefused = true))
            write.conclude(verified = false, uncertain = true)
        }
        refused()
        assertFalse(tasks.operatorRetry(owner).needsConfirmation("app", "发送"))
        val earlier = tasks.operatorRetry(owner)
        earlier.needsConfirmation("app", "发送")
        earlier.enterDriver()
        earlier.conclude(verified = false, uncertain = true)
        refused()
        assertTrue(tasks.operatorRetry(owner).needsConfirmation("app", "发送"))
    }

    @Test fun hardRulesRefuseWhileLockedEvenWhenConfirmationsAreWaived() {
        for (mode in listOf(ConfirmMode.ASK, ConfirmMode.ALWAYS)) {
            val gate = SafetyGate({ PhonePolicies(confirmMode = mode, denyPackages = listOf("com.icbc")) }, PhoneTasks(), { null })
            fun rule(pkg: String) = (gate.checkWrite(WriteKind.TAP, target(), pkg, null) as SafetyGate.Verdict.Refuse).rule
            assertEquals("deny-list", rule("com.icbc"))
            assertEquals("deny-list", gate.checkRead("com.icbc", null)?.rule)
            assertNull(gate.checkRead(SafetyRules.OWN_PACKAGE, null))
            assertNull(gate.checkOpen(SafetyRules.OWN_PACKAGE, null))
            assertTrue(gate.checkWrite(WriteKind.TAP, target(password = true), "example.app", null) !is SafetyGate.Verdict.Refuse)
        }
    }

    @Test fun hardRefusalsAreOnlyDenyList() {
        val gate = SafetyGate({ PhonePolicies(denyPackages = listOf("com.icbc")) }, PhoneTasks(), { null })
        assertEquals("deny-list", gate.checkRead("com.icbc", null)?.rule)
        assertNull(gate.checkRead(SafetyRules.OWN_PACKAGE, null))
        assertTrue(gate.checkWrite(WriteKind.TAP, target(password = true), "com.android.settings", null) !is SafetyGate.Verdict.Refuse)
    }

    @Test fun handoffCauseComesOnlyFromHardRefusals() {
        assertEquals(HandoffCause.SECRET, HandoffCause.ofDecision("refused:secret-field"))
        assertEquals(HandoffCause.SYSTEM, HandoffCause.ofDecision("refused:system-page"))
        assertEquals(HandoffCause.DENY_LIST, HandoffCause.ofDecision("refused:deny-list"))
        for (d in listOf(null, "ok", "denied", "refused:no-gate", "refused:own-app", "secret-field")) {
            assertNull(d, HandoffCause.ofDecision(d))
        }
    }

    @Test fun firstAppSensitiveWordsAndWechatRequireConfirmation() {
        val tasks = PhoneTasks()
        tasks.begin()
        val gate = SafetyGate({ PhonePolicies() }, tasks, { null })
        fun confirm(pkg: String, target: TargetInfo = target()) =
            gate.checkWrite(WriteKind.TAP, target, pkg, null) as SafetyGate.Verdict.Confirm
        assertEquals("first-in-app", confirm("example.app").reason)
        tasks.approve("example.app")
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target(), "example.app", null))
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target("发送"), "example.app", null))
        tasks.approve("com.tencent.mm")
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target(), "com.tencent.mm", null))
    }

    @Test fun missingUserGateRefusesInsteadOfApproving() {
        val gate = SafetyGate({ PhonePolicies() }, PhoneTasks(), { null })
        val verdict = gate.checkWrite(WriteKind.TAP, target(), "example.app", null)
        val result = gate.resolve(verdict, SerialWorker.Scope()) as SafetyGate.Result.No
        assertEquals("refused:no-gate", result.decision)
        assertEquals(PhoneTasks.NO_CONFIRM_MESSAGE + "。", result.message)
    }

    @Test fun roundGrantAnswersOnlyTheSameAppAndKind() {
        val tasks = PhoneTasks()
        val owner = (tasks.begin() as PhoneTasks.Begin.Go).owner
        val gate = SafetyGate({ PhonePolicies() }, tasks, {
            object : UserGate {
                override fun confirm(request: ConfirmRequest): Decision {
                    assertEquals(owner.taskId, checkNotNull(request.owner).taskId)
                    return Decision.ALLOW_APP_FOR_TASK
                }
                override fun handoff(reason: String, timeoutMs: Long) = error("unexpected handoff")
                override fun status(text: String?) {}
            }
        })
        val first = gate.checkWrite(WriteKind.TAP, target("发送"), "example.app", "Example") as SafetyGate.Verdict.Confirm
        assertEquals("first-in-app", first.reason)
        assertEquals("confirmed-app", (gate.resolve(first, SerialWorker.Scope(), owner) as SafetyGate.Result.Go).decision)
        assertTrue(tasks.hasGrant("example.app", first.reason))
        // 同 app 同类动作本轮不再询问。
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target("发送"), "example.app", "Example"))
        // 同类但另一个 app、同 app 但另一类动作仍要问。
        assertTrue(gate.checkWrite(WriteKind.TAP, target("发送"), "other.app", "Other") is SafetyGate.Verdict.Confirm)
        assertSame(SafetyGate.Verdict.Allow, gate.checkWrite(WriteKind.TAP, target("删除"), "example.app", "Example"))
        // 下一轮是新任务：重新询问。
        tasks.endTask(); tasks.begin()
        assertTrue(gate.checkWrite(WriteKind.TAP, target("发送"), "example.app", "Example") is SafetyGate.Verdict.Confirm)
    }

    @Test fun unknownCoordinatesAndLongSwipeHonorTaskAndGlobalWaivers() {
        for (mode in ConfirmMode.entries) {
            val tasks = PhoneTasks().apply { begin(); waive() }
            val gate = SafetyGate({ PhonePolicies(confirmMode = mode) }, tasks, { null })
            for (gesture in listOf(PhoneAction.CoordinateGesture.LONG, PhoneAction.CoordinateGesture.SWIPE)) {
                val action = PhoneAction.TapXY("s1", 10, 20, gesture, 30, 40, 400)
                repeat(2) {
                    val verdict = gate.checkWrite(WriteKind.TAP_XY, null, "example.app", "Example",
                        point = 10 to 20, coordinate = action)
                    if (mode == ConfirmMode.ASK) {
                        val question = verdict as SafetyGate.Verdict.Confirm
                        assertFalse(question.request.firstInApp)
                        assertTrue(question.request.allowRound)
                    } else assertSame(SafetyGate.Verdict.Allow, verdict)
                }
            }
            // ASK 下的同 App / 动作授权仍不代替坐标确认；TASK / ALWAYS 免确认照常生效。
            val owner = tasks.activeOwner()!!
            assertTrue(tasks.confirmIfCurrent(owner, pkg = "example.app",
                grant = PhoneTasks.grantKey("example.app", "tap_xy")))
            assertEquals(mode == ConfirmMode.ASK, gate.checkWrite(WriteKind.TAP_XY, null, "example.app", "Example",
                point = 10 to 20, coordinate = PhoneAction.TapXY("s1", 10, 20,
                    PhoneAction.CoordinateGesture.LONG, 30, 40, 400)) is SafetyGate.Verdict.Confirm)
        }
    }

}
