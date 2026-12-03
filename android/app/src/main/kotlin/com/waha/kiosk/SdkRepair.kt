package com.waha.kiosk

/**
 * Repair of the terminal's USB port after a thread inside the Geidea SDK died
 * while opening it.
 *
 * The SDK is then left holding a half-made port object. Anything that closes it
 * (closeUsbSerialConnection, disconnectUsbSerialConnection, or stopping its USB
 * service) fails on the missing USB connection and takes the whole app down.
 * connectUsbSerialConnection does not close it first: it opens a new port that
 * replaces the broken one. So while the port is broken this app only connects.
 * It never closes or disconnects.
 *
 * Pure logic, so the tests need no device, SDK or real waiting.
 */
class SdkPortState(
    private val maxAttempts: Int = 3,
    private val windowMs: Long = 10 * 60_000L,
    private val clock: () -> Long,
) {
    private val attempts = ArrayDeque<Long>()
    private var working = false

    /** True from an SDK crash until a port really opens or a payment is approved. */
    @get:Synchronized
    var broken = false
        private set

    /** True when the reconnect attempts are used up and the port is still broken.
     *  Logged only: the app does not restart for it. The next port open or
     *  approved payment clears it. */
    @get:Synchronized
    var repairFailed = false
        private set

    /** Marks the port broken. True when the caller must start the repair worker. */
    @Synchronized
    fun onSdkCrash(): Boolean {
        broken = true
        repairFailed = false
        if (working) return false
        working = true
        return true
    }

    /** The port opened, or a payment was approved over it. True if it was broken. */
    @Synchronized
    fun onPortHealthy(): Boolean {
        val was = broken
        broken = false
        repairFailed = false
        return was
    }

    /** One reconnect attempt, if the limit for the window allows another. */
    @Synchronized
    fun tryAcquireAttempt(): Boolean {
        val now = clock()
        while (attempts.isNotEmpty() && now - attempts.first() >= windowMs) attempts.removeFirst()
        if (attempts.size >= maxAttempts) return false
        attempts.addLast(now)
        return true
    }

    /** Ends the worker if the port is healthy. False: it broke again, carry on. */
    @Synchronized
    fun finishIfHealthy(): Boolean {
        if (broken) return false
        working = false
        return true
    }

    /** Ends the worker without a repair. False if the port turned healthy meanwhile. */
    @Synchronized
    fun giveUp(): Boolean {
        working = false
        if (!broken) return false
        repairFailed = true
        return true
    }
}

/**
 * The repair worker: wait until USB has settled, connect, wait for the port to
 * open, and repeat while the attempt limit allows. Runs on its own thread.
 */
class SdkRepairRunner(
    private val state: SdkPortState,
    private val usbSettled: () -> Boolean,
    private val connect: () -> Unit,
    private val log: (String) -> Unit,
    private val onGaveUp: () -> Unit,
    private val waitUntil: (Long, () -> Boolean) -> Boolean =
        { maxMs, condition -> ServiceRecovery.waitUntil(maxMs, condition = condition) },
    private val settleMaxMs: Long = 60_000L,
    private val openMaxMs: Long = 15_000L,
) {
    fun run() {
        while (true) {
            if (state.finishIfHealthy()) {
                log("SDK REPAIR: the port is open again, no restart needed")
                return
            }
            // A connect while the terminal is still dropping in and out is what
            // broke the port in the first place.
            if (!waitUntil(settleMaxMs) { !state.broken || usbSettled() }) {
                giveUp("USB did not stay connected")
                return
            }
            if (!state.broken) continue
            if (!state.tryAcquireAttempt()) {
                giveUp("no reconnect attempts left")
                return
            }
            log("SDK REPAIR: connecting again (the broken port is not closed first)")
            connect()
            if (!waitUntil(openMaxMs) { !state.broken }) {
                log("SDK REPAIR: the port did not open within ${openMaxMs / 1000}s")
            }
        }
    }

    private fun giveUp(why: String) {
        if (!state.giveUp()) {
            log("SDK REPAIR: the port is open again, no restart needed")
            return
        }
        log("SDK REPAIR: failed ($why)")
        onGaveUp()
    }
}
