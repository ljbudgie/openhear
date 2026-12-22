package org.openhear.companion.core

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

class WristbandPacketTest {
    private fun ints(p: ByteArray) = p.map { it.toInt() and 0xFF }

    @Test
    fun packetIsClassIntensityPattern() {
        for (cls in SoundClass.entries.filter { it != SoundClass.SILENCE }) {
            assertEquals(listOf(cls.id, 180, cls.id), ints(WristbandPacket.forClass(cls)), cls.key)
        }
    }

    @Test
    fun canonicalIdsMatchTheMapper() {
        val expected = mapOf(
            "silence" to 0, "voice" to 1, "doorbell" to 2, "alarm" to 3, "dog" to 4,
            "traffic" to 5, "media" to 6, "knock" to 7, "baby_cry" to 8, "phone" to 9,
        )
        assertEquals(expected, SoundClass.entries.associate { it.key to it.id })
    }

    @Test
    fun intensityIsCappedAt180() {
        assertEquals(180, WristbandPacket.MAX_INTENSITY)
        assertEquals(listOf(3, 180, 3), ints(WristbandPacket.build(3, 200, 3)))
        assertEquals(listOf(3, 180, 3), ints(WristbandPacket.build(3, 255, 3)))
        assertEquals(listOf(3, 180, 3), ints(WristbandPacket.forClass(SoundClass.ALARM, 255)))
        assertEquals(listOf(3, 120, 3), ints(WristbandPacket.build(3, 120, 3)))
        assertEquals(listOf(3, 0, 3), ints(WristbandPacket.build(3, -7, 3)))
    }

    @Test
    fun silenceIsAllZero() {
        assertContentEquals(byteArrayOf(0, 0, 0), WristbandPacket.forClass(SoundClass.SILENCE))
    }

    @Test
    fun packetIsThreeBytes() {
        assertEquals(3, WristbandPacket.build(9, 180, 9).size)
    }

    @Test
    fun idsOutsideAByteAreRejected() {
        assertFailsWith<IllegalArgumentException> { WristbandPacket.build(256, 100, 1) }
        assertFailsWith<IllegalArgumentException> { WristbandPacket.build(1, 100, -1) }
    }

    @Test
    fun hexMatchesTheBenchLogFormat() {
        assertEquals("02 B4 02", WristbandPacket.hex(WristbandPacket.forClass(SoundClass.DOORBELL)))
    }

    @Test
    fun uuidsMatchTheFirmware() {
        assertEquals("6E400002-B5A3-F393-E0A9-E50E24DCCA9E", WristbandPacket.UART_RX_UUID)
        assertEquals("6E400001-B5A3-F393-E0A9-E50E24DCCA9E", WristbandPacket.UART_SERVICE_UUID)
        assertEquals("OpenHear-v2", WristbandPacket.DEVICE_NAME)
    }
}
