package io.github.ccch1mneyyy.dsh_app.phone

import org.junit.Assert.*
import org.junit.Test

class PhoneStopSourceTest {
    @Test fun bothScreenReceiversKeepTheScreenSourceAndOriginalHold() {
        var time = 1_000L
        val tasks = PhoneTasks(clock = { time }, stopHoldMs = 30)
        tasks.begin()
        tasks.publish(tasks.stopActiveDeferred("screen off", PhoneTasks.StopSource.SCREEN_OFF))
        val epoch = tasks.admissionEpoch()
        time += 15
        tasks.publish(tasks.stopActiveDeferred("second receiver", PhoneTasks.StopSource.SCREEN_OFF))
        assertEquals("SCREEN_OFF", tasks.snapshot().toMap()["stopSource"])
        assertTrue(tasks.snapshot().interrupted)
        assertTrue(tasks.admissionEpoch() > epoch)
        time += 15
        assertFalse(tasks.snapshot().stopped)
        assertNull(tasks.snapshot().stopSource)
    }

}
