package com.waha.kiosk

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SdkRepairTest {
    private var now = 1_000L
    private fun state() = SdkPortState(clock = { now })

    private var connects = 0
    private var gaveUp = 0
    private val logs = mutableListOf<String>()

    /** A runner on a fake clock: waiting advances [now] instead of sleeping. */
    private fun runner(s: SdkPortState, settled: () -> Boolean = { true }, onConnect: () -> Unit = {}) =
        SdkRepairRunner(
            state = s,
            usbSettled = settled,
            connect = { connects++; onConnect() },
            log = { logs.add(it) },
            onGaveUp = { gaveUp++ },
            waitUntil = { maxMs, condition ->
                ServiceRecovery.waitUntil(maxMs, pollMs = 1_000L, now = { now }, sleep = { now += it }, condition = condition)
            },
        )

    @Test fun aCrashMarksThePortBrokenAndStartsOneWorker() {
        val s = state()
        assertFalse(s.broken)
        assertTrue(s.onSdkCrash())
        assertTrue(s.broken)
        assertFalse(s.onSdkCrash())
    }

    @Test fun repairEndsWhenThePortOpens() {
        val s = state()
        s.onSdkCrash()
        runner(s, onConnect = { s.onPortHealthy() }).run()
        assertEquals(1, connects)
        assertEquals(0, gaveUp)
        assertFalse(s.broken)
        assertFalse(s.repairFailed)
        assertTrue("a later crash starts a new worker", s.onSdkCrash())
    }

    @Test fun threeAttemptsThenItGivesUp() {
        val s = state()
        s.onSdkCrash()
        runner(s).run()
        assertEquals(3, connects)
        assertEquals(1, gaveUp)
        assertTrue(s.broken)
        assertTrue(s.repairFailed)
    }

    @Test fun aPortThatOpensAndFailsAgainStillCountsEveryAttempt() {
        val s = state()
        repeat(3) {
            assertTrue(s.onSdkCrash())
            runner(s, onConnect = { s.onPortHealthy() }).run()
        }
        s.onSdkCrash()
        runner(s).run()
        assertEquals(3, connects)
        assertEquals(1, gaveUp)
        assertTrue(s.repairFailed)
    }

    @Test fun attemptsComeBackAfterTenMinutes() {
        val s = state()
        repeat(3) { assertTrue(s.tryAcquireAttempt()) }
        assertFalse(s.tryAcquireAttempt())
        now += 10 * 60_000L
        assertTrue(s.tryAcquireAttempt())
    }

    @Test fun noConnectWhileUsbKeepsDropping() {
        val s = state()
        s.onSdkCrash()
        runner(s, settled = { false }).run()
        assertEquals(0, connects)
        assertTrue(s.repairFailed)
    }

    @Test fun waitsForUsbToSettleBeforeConnecting() {
        val s = state()
        s.onSdkCrash()
        val settledAt = now + 5_000L
        var connectedAt = 0L
        runner(s, settled = { now >= settledAt }, onConnect = { connectedAt = now; s.onPortHealthy() }).run()
        assertTrue(connectedAt >= settledAt)
    }

    @Test fun aPortOpenedByTheLibraryItselfNeedsNoConnect() {
        val s = state()
        s.onSdkCrash()
        runner(s, settled = { s.onPortHealthy(); false }).run()
        assertEquals(0, connects)
        assertEquals(0, gaveUp)
    }

    @Test fun aLatePortOpenClearsAFailedRepair() {
        val s = state()
        s.onSdkCrash()
        runner(s).run()
        assertTrue(s.onPortHealthy())
        assertFalse(s.repairFailed)
        assertFalse(s.broken)
    }
}
