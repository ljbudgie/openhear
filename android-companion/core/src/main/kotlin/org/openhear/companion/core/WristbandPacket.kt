package org.openhear.companion.core

/**
 * The canonical OpenHear wristband packet, as defined in stream/haptic_packet.py:
 *
 *     byte 0: sound_class_id
 *     byte 1: intensity
 *     byte 2: pattern_id
 *
 * The v2 XIAO firmware caps intensity at 180 (MAX_INTENSITY in
 * openhear_v2_xiao_nrf52840.ino). This app never sends more than that, so the
 * strength setting means what it says.
 */
object WristbandPacket {
    const val LENGTH = 3

    /** Same cap as MAX_INTENSITY in the v2 firmware. */
    const val MAX_INTENSITY = 180

    /** Default strength: the firmware cap, as on the verified Mac bench run. */
    const val DEFAULT_INTENSITY = 180

    /** Nordic UART Service, advertised by the v2 firmware. */
    const val UART_SERVICE_UUID = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"

    /** Nordic UART RX characteristic: the companion writes packets here. */
    const val UART_RX_UUID = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"

    /** Advertised name of the v2 XIAO firmware. */
    const val DEVICE_NAME = "OpenHear-v2"

    fun clampIntensity(value: Int): Int = value.coerceIn(0, MAX_INTENSITY)

    /**
     * Builds [soundClassId, intensity, patternId]. Intensity is clamped to
     * 0..180. Class and pattern ids must fit in one byte.
     */
    fun build(soundClassId: Int, intensity: Int, patternId: Int): ByteArray {
        require(soundClassId in 0..255) { "sound_class_id must be 0..255, got $soundClassId" }
        require(patternId in 0..255) { "pattern_id must be 0..255, got $patternId" }
        return byteArrayOf(
            soundClassId.toByte(),
            clampIntensity(intensity).toByte(),
            patternId.toByte(),
        )
    }

    /**
     * Packet for a detected class at the chosen strength. Silence is sent as
     * [0, 0, 0], which the firmware treats as "stop".
     */
    fun forClass(soundClass: SoundClass, intensity: Int = DEFAULT_INTENSITY): ByteArray {
        if (soundClass == SoundClass.SILENCE) return build(0, 0, 0)
        return build(soundClass.id, intensity, soundClass.patternId)
    }

    fun hex(packet: ByteArray): String =
        packet.joinToString(" ") { "%02X".format(it.toInt() and 0xFF) }
}
