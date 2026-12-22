package org.openhear.companion.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class AlertGateTest {
    private fun c(cls: SoundClass, conf: Double) = Classification(cls, conf, cls.key)

    @Test
    fun cooldownsMatchTheMacPolicy() {
        val gate = AlertGate()
        assertEquals(800L, gate.cooldownFor(SoundClass.ALARM))
        assertEquals(1200L, gate.cooldownFor(SoundClass.DOORBELL))
        assertEquals(1000L, gate.cooldownFor(SoundClass.VOICE))
        assertEquals(1500L, gate.cooldownFor(SoundClass.DOG))
        assertEquals(2000L, gate.cooldownFor(SoundClass.TRAFFIC))
        assertEquals(3000L, gate.cooldownFor(SoundClass.MEDIA))
        for (cls in listOf(SoundClass.KNOCK, SoundClass.BABY_CRY, SoundClass.PHONE)) {
            assertEquals(1500L, gate.cooldownFor(cls), cls.key)
        }
    }

    @Test
    fun belowPointSixIsHeldBack() {
        val gate = AlertGate()
        assertEquals("low_confidence", gate.decide(c(SoundClass.DOORBELL, 0.59), 0).reason)
        assertTrue(gate.decide(c(SoundClass.DOORBELL, 0.6), 0).shouldFire)
    }

    @Test
    fun silenceNeverFires() {
        assertFalse(AlertGate().decide(c(SoundClass.SILENCE, 0.99), 0).shouldFire)
    }

    @Test
    fun repeatsInsideTheCooldownAreHidden() {
        val gate = AlertGate()
        assertTrue(gate.decide(c(SoundClass.DOORBELL, 0.9), 10_000).shouldFire)
        assertEquals("cooldown", gate.decide(c(SoundClass.DOORBELL, 0.9), 11_000).reason)
        assertEquals("cooldown", gate.decide(c(SoundClass.DOORBELL, 0.9), 11_199).reason)
        assertTrue(gate.decide(c(SoundClass.DOORBELL, 0.9), 11_200).shouldFire)
    }

    @Test
    fun cooldownsArePerClass() {
        val gate = AlertGate()
        assertTrue(gate.decide(c(SoundClass.MEDIA, 0.9), 0).shouldFire)
        assertTrue(gate.decide(c(SoundClass.ALARM, 0.9), 100).shouldFire)
    }

    @Test
    fun knockBabyCryAndPhoneFireByDefault() {
        val gate = AlertGate()
        for (cls in listOf(SoundClass.KNOCK, SoundClass.BABY_CRY, SoundClass.PHONE)) {
            assertTrue(gate.decide(c(cls, 0.9), 0).shouldFire, cls.key)
        }
    }

    @Test
    fun macPriorityTableOptionSuppressesUnlistedClasses() {
        val gate = AlertGate(matchMacPriorityTable = true)
        assertEquals("not_actionable", gate.decide(c(SoundClass.KNOCK, 0.9), 0).reason)
        assertTrue(gate.decide(c(SoundClass.ALARM, 0.9), 0).shouldFire)
    }

    @Test
    fun resetForgetsCooldowns() {
        val gate = AlertGate()
        assertTrue(gate.decide(c(SoundClass.MEDIA, 0.9), 0).shouldFire)
        gate.reset()
        assertTrue(gate.decide(c(SoundClass.MEDIA, 0.9), 10).shouldFire)
    }

    @Test
    fun pipelineProducesTheCanonicalPacket() {
        val pipeline = AlertPipeline()
        val out = pipeline.process(mapOf("Smoke detector, smoke alarm" to 0.91, "Speech" to 0.3), 0)
        assertEquals(SoundClass.ALARM, out.classification.soundClass)
        assertEquals(listOf(3, 180, 3), out.packet!!.map { it.toInt() and 0xFF })
        // Same alarm again inside 800 ms: nothing sent.
        assertNull(pipeline.process(mapOf("Smoke detector, smoke alarm" to 0.91), 500).packet)
    }

    @Test
    fun pipelineCapsTheChosenIntensity() {
        val pipeline = AlertPipeline(intensity = 255)
        val out = pipeline.process(mapOf("Knock" to 0.95), 0)
        assertEquals(listOf(7, 180, 7), out.packet!!.map { it.toInt() and 0xFF })
    }
}
