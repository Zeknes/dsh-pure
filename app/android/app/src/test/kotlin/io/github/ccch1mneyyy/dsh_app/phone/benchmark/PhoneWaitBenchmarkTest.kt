package io.github.ccch1mneyyy.dsh_app.phone.benchmark

import io.github.ccch1mneyyy.dsh_app.phone.runtime.RuntimeWaiter
import io.github.ccch1mneyyy.dsh_app.phone.runtime.WaitedFor
import java.io.File
import org.junit.Assert.*
import org.junit.Test

class PhoneWaitBenchmarkTest {
    @Test fun aSilentFrameUpdateCannotWakeTheRuntimeClock() {
        val clock = BenchmarkClock()
        var frameReady = false
        clock.schedule(50, accessibility = false) { frameReady = true }
        clock.awaitChange(0, 301) { false }
        assertTrue(frameReady)
        assertEquals(301L, clock.nowMs())
        assertEquals(300L, clock.waitMs)
        assertEquals(0L, clock.stamp().count)
        clock.schedule(20, type = "window_changed")
        clock.awaitChange(0, 500) { false }
        assertEquals(321L, clock.nowMs())
        assertEquals(321L, clock.stamp().atMs) // Absolute clock, not the report's relative event time.
        assertEquals(320L, clock.deliveredEvents().single().atMs)
    }

    @Test fun cancellationAndAnExpiredDeadlineDoNotConsumeAnotherWait() {
        val clock = BenchmarkClock()
        var cancelled = false
        clock.schedule(20, accessibility = false) { cancelled = true }
        clock.awaitChange(0, 501) { cancelled }
        assertEquals(20L, clock.waitMs)
        clock.awaitChange(0, 1) { false }
        assertEquals(21L, clock.nowMs())
        assertEquals(20L, clock.waitMs)
    }

    @Test fun anEventDeliveredDuringCaptureIsNotLostAndCaptureTimeIsNotCountedTwice() {
        val clock = BenchmarkClock()
        val reads = mutableListOf<Long>()
        clock.schedule(3)
        val result = RuntimeWaiter(clock).await(since = 0, firstMs = 1_500, quietMs = 300, timeoutMs = 3_000,
            cancelled = { false }, read = { clock.advance(5); reads += clock.now; "unchanged" },
            ready = { true }, same = { a, b -> a == b }, changed = { false })
        assertEquals(listOf(6L, 11L, 309L), reads)
        assertEquals(293L, clock.waitMs)
        assertEquals(clock.waitMs + reads.size * 5L, result.waitMs)
        assertEquals(WaitedFor.STABLE, result.waitedFor)
    }
}
