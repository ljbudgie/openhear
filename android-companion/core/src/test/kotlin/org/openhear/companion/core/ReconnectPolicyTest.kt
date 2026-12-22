package org.openhear.companion.core

import kotlin.test.Test
import kotlin.test.assertEquals

class ReconnectPolicyTest {
    @Test
    fun retriesBackOffAndCapAtTenSeconds() {
        val p = ReconnectPolicy()
        p.userConnect()
        val delays = (1..7).map { (p.linkLost() as ReconnectPolicy.Action.RetryAfter).delayMs }
        assertEquals(listOf(1000L, 2000L, 4000L, 8000L, 10000L, 10000L, 10000L), delays)
    }

    @Test
    fun aSuccessfulConnectionResetsTheBackoff() {
        val p = ReconnectPolicy()
        p.userConnect()
        p.linkLost(); p.linkLost()
        p.connected()
        assertEquals(1000L, (p.linkLost() as ReconnectPolicy.Action.RetryAfter).delayMs)
    }

    @Test
    fun aDisconnectTheUserAskedForIsNotRetried() {
        val p = ReconnectPolicy()
        p.userConnect()
        p.userDisconnect()
        assertEquals(ReconnectPolicy.Action.StayIdle, p.linkLost())
    }

    @Test
    fun nothingIsRetriedBeforeTheUserConnects() {
        assertEquals(ReconnectPolicy.Action.StayIdle, ReconnectPolicy().linkLost())
    }
}
