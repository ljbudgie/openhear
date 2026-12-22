package org.openhear.companion.core

/**
 * Decides what the Bluetooth client does after something happens.
 *
 * Pure logic, so the reconnect behaviour can be tested without a phone:
 * while the user wants a connection, a dropped link or a failed attempt leads
 * to another try after a short, growing delay (1, 2, 4, 8, then 10 seconds).
 * A connection the user closed on purpose is not retried.
 */
class ReconnectPolicy {
    var wanted: Boolean = false
        private set
    private var failures = 0

    fun userConnect() {
        wanted = true
        failures = 0
    }

    fun userDisconnect() {
        wanted = false
        failures = 0
    }

    fun connected() {
        failures = 0
    }

    /** Called on a disconnect, a failed connect, or a scan that found nothing. */
    fun linkLost(): Action {
        if (!wanted) return Action.StayIdle
        val delay = RETRY_DELAYS_MS[minOf(failures, RETRY_DELAYS_MS.size - 1)]
        failures++
        return Action.RetryAfter(delay)
    }

    sealed class Action {
        object StayIdle : Action()
        data class RetryAfter(val delayMs: Long) : Action()
    }

    companion object {
        val RETRY_DELAYS_MS = listOf(1000L, 2000L, 4000L, 8000L, 10000L)
    }
}
