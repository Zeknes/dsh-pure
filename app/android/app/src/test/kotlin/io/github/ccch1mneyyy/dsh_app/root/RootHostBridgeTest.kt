package io.github.ccch1mneyyy.dsh_app.root

import io.github.ccch1mneyyy.dsh_app.phone.Json
import org.junit.Assert.*
import org.junit.Test
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.io.PrintWriter
import java.net.Socket
import java.nio.file.Files
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

class RootHostBridgeTest {
    private class FakeBackend : RootHostBridge.Backend {
        @Volatile var unlocked = true
        @Volatile var bridgeEnabled = true
        @Volatile var locked = false
        @Volatile var policy = RootApprovalPolicy.ASK_EVERY_TIME
        @Volatile var expiresAt: Long? = null
        @Volatile var confirmOutcome = RootConfirmation.Outcome.ALLOWED
        val confirmCalls = AtomicInteger(0)
        val confirmSummaries = mutableListOf<String>()
        val cancelledJobs = mutableListOf<String>()
        val cancelLatch = AtomicReference<CountDownLatch?>(null)
        val execStarted = AtomicReference<CountDownLatch?>(null)
        @Volatile var blockExec = false
        val audits = mutableListOf<String>()

        override fun isGateUnlocked(): Boolean = unlocked
        override fun isBridgeEnabled(): Boolean = bridgeEnabled
        override fun isLocked(): Boolean = locked
        override fun policy(): RootApprovalPolicy = policy
        override fun sessionExpiresAt(): Long? = expiresAt
        override fun statusPayload(): Map<String, Any?> = mapOf(
            "unlocked" to unlocked,
            "bridgeEnabled" to bridgeEnabled,
            "policy" to policy.wire,
            "activePty" to 0,
        )

        override fun confirm(client: String, method: String, summary: String, stillWanted: () -> Boolean): RootConfirmation.Outcome {
            confirmCalls.incrementAndGet()
            synchronized(confirmSummaries) { confirmSummaries += summary }
            return confirmOutcome
        }

        override fun execute(
            jobId: String,
            command: String,
            timeoutMs: Long,
            cwd: String?,
            maxOutputBytes: Int,
            stillWanted: () -> Boolean,
        ): Map<String, Any?> {
            execStarted.get()?.countDown()
            if (blockExec) {
                val deadline = System.currentTimeMillis() + 5_000L
                while (stillWanted() && System.currentTimeMillis() < deadline) {
                    Thread.sleep(20)
                }
                if (!stillWanted()) throw RootDaemonException("cancelled", "Cancelled")
            }
            return mapOf(
                "exitCode" to 0,
                "signal" to null,
                "stdout" to "ran:$command",
                "stderr" to "",
                "truncated" to false,
                "timedOut" to false,
                "durationMs" to 1L,
            )
        }

        override fun cancelJob(jobId: String) {
            synchronized(cancelledJobs) { cancelledJobs += jobId }
            cancelLatch.get()?.countDown()
        }

        override fun fsCall(op: String, params: Map<String, Any?>, stillWanted: () -> Boolean): Map<String, Any?> =
            mapOf("path" to params["path"], "ok" to true, "op" to op)

        override fun recordAudit(client: String, method: String, target: String, outcome: String) {
            synchronized(audits) { audits += "$client|$method|$target|$outcome" }
        }
    }

    private fun rpc(writer: PrintWriter, reader: BufferedReader, request: Map<String, Any?>): Map<*, *> {
        writer.println(Json.write(request))
        val line = reader.readLine() ?: error("EOF from bridge")
        return Json.parse(line) as Map<*, *>
    }

    @Test fun handshakeRejectsBadTokenAndSupportsHmacChallenge() {
        val backend = FakeBackend()
        val bridge = RootHostBridge(backend, enableAbstractSocket = false)
        val ep = bridge.start(withTcp = true)
        try {
            // Bad token is rejected with unauthorized error.
            val port = ep.tcpPort!!
            Socket("127.0.0.1", port).use { s ->
                s.soTimeout = 3000
                val w = PrintWriter(OutputStreamWriter(s.getOutputStream(), Charsets.UTF_8), true)
                val r = BufferedReader(InputStreamReader(s.getInputStream(), Charsets.UTF_8))
                w.println(Json.write(mapOf("dshRoot" to 1, "token" to "wrong-token", "client" to "test")))
                val resp = Json.parse(r.readLine()!!) as Map<*, *>
                assertEquals(false, resp["ok"])
                assertEquals("unauthorized", (resp["error"] as Map<*, *>)["code"])
            }

            // Valid token + challenge returns verified HMAC-SHA256.
            Socket("127.0.0.1", port).use { s ->
                s.soTimeout = 3000
                val w = PrintWriter(OutputStreamWriter(s.getOutputStream(), Charsets.UTF_8), true)
                val r = BufferedReader(InputStreamReader(s.getInputStream(), Charsets.UTF_8))
                val challenge = "0123456789abcdef"
                w.println(Json.write(mapOf("dshRoot" to 1, "token" to ep.token, "client" to "claude", "challenge" to challenge)))
                val ack = Json.parse(r.readLine()!!) as Map<*, *>
                assertEquals(true, ack["ok"])
                assertEquals(RootHostBridge.hmacSha256Hex(ep.token, challenge), ack["mac"])

                val st = rpc(w, r, mapOf("id" to 1, "method" to "root.status", "params" to emptyMap<String, Any>()))
                val result = st["result"] as Map<*, *>
                assertEquals(true, result["unlocked"])
                assertEquals("askEveryTime", result["policy"])
            }
        } finally {
            bridge.stop()
        }
    }

    @Test fun boundsPerConnectionInFlightRequestsWhileAllowingCancel() {
        val backend = FakeBackend().apply {
            policy = RootApprovalPolicy.TIMED_SESSION
            expiresAt = System.currentTimeMillis() + 60_000L
            blockExec = true
        }
        val allStarted = CountDownLatch(RootHostBridge.MAX_IN_FLIGHT_PER_CONN)
        backend.execStarted.set(allStarted)
        val bridge = RootHostBridge(backend, enableAbstractSocket = false)
        val ep = bridge.start(withTcp = true)
        try {
            Socket("127.0.0.1", ep.tcpPort!!).use { s ->
                s.soTimeout = 3000
                val w = PrintWriter(OutputStreamWriter(s.getOutputStream(), Charsets.UTF_8), true)
                val r = BufferedReader(InputStreamReader(s.getInputStream(), Charsets.UTF_8))
                w.println(Json.write(mapOf("dshRoot" to 1, "token" to ep.token, "client" to "flood")))
                assertEquals(true, (Json.parse(r.readLine()!!) as Map<*, *>)["ok"])

                for (i in 1..RootHostBridge.MAX_IN_FLIGHT_PER_CONN) {
                    w.println(Json.write(mapOf("id" to i, "method" to "root.exec", "params" to mapOf("command" to "sleep 60"))))
                }
                assertTrue(allStarted.await(3, TimeUnit.SECONDS))

                // Request beyond per-connection cap gets immediate busy without blocking cancel.
                val busy = rpc(w, r, mapOf("id" to 999, "method" to "root.exec", "params" to mapOf("command" to "id")))
                assertEquals("busy", (busy["error"] as Map<*, *>)["code"])

                // root.cancel still succeeds while all worker slots are occupied.
                // The cancelled exec answers on its own thread, so its reply may come first.
                var cancelReply = rpc(w, r, mapOf("id" to 1000, "method" to "root.cancel", "params" to mapOf("id" to 1)))
                if ((cancelReply["error"] as? Map<*, *>)?.get("code") == "cancelled") {
                    cancelReply = Json.parse(r.readLine()!!) as Map<*, *>
                }
                assertEquals(true, (cancelReply["result"] as Map<*, *>)["ok"])
            }
        } finally {
            bridge.stop()
        }
    }
}
