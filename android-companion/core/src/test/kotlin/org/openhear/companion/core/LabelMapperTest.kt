package org.openhear.companion.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class LabelMapperTest {
    /** Every YAMNet label mapped by stream/sound_classifier.py, generated from that module. */
    private fun reference(): Map<String, String?> {
        val text = javaClass.classLoader.getResource("label_map_reference.json")!!.readText()
        val entry = Regex("^\"(.*)\": (null|\"(.*)\"),?$")
        val out = LinkedHashMap<String, String?>()
        for (line in text.lines()) {
            val m = entry.find(line.trim()) ?: continue
            out[m.groupValues[1]] = if (m.groupValues[2] == "null") null else m.groupValues[3]
        }
        return out
    }

    @Test
    fun everyYamnetLabelMapsAsTheMacPathDoes() {
        val ref = reference()
        assertEquals(521, ref.size)
        val mismatches = ref.filter { (label, expected) -> LabelMapper.mapLabel(label) != expected }
        assertEquals(emptyMap(), mismatches)
    }

    @Test
    fun trafficIsAnAllowlistNotAKeyword() {
        assertEquals("traffic", LabelMapper.mapLabel("Vehicle horn, car horn, honking"))
        assertEquals("traffic", LabelMapper.mapLabel("Reversing beeps"))
        assertNull(LabelMapper.mapLabel("Car"))
        assertNull(LabelMapper.mapLabel("Engine"))
        assertNull(LabelMapper.mapLabel("Truck"))
    }

    @Test
    fun diallingIsNotARingingPhone() {
        assertNull(LabelMapper.mapLabel("Telephone dialing, DTMF"))
        assertEquals("phone", LabelMapper.mapLabel("Telephone bell ringing"))
    }

    @Test
    fun wholeWordsOnly() {
        // "tap" is not "knock"; "doorbell" is a keyword of its own.
        assertNull(LabelMapper.mapLabel("Tap"))
        assertEquals("doorbell", LabelMapper.mapLabel("Doorbell"))
    }

    @Test
    fun highestScoringMappedLabelWins() {
        val c = LabelMapper.classify(mapOf("Speech" to 0.4, "Doorbell" to 0.7, "Babbling" to 0.99))
        assertEquals(SoundClass.DOORBELL, c.soundClass)
        assertEquals("Doorbell", c.sourceLabel)
    }

    @Test
    fun belowClassifierFloorIsSilence() {
        assertEquals(SoundClass.SILENCE, LabelMapper.classify(mapOf("Knock" to 0.19)).soundClass)
        assertEquals(SoundClass.KNOCK, LabelMapper.classify(mapOf("Knock" to 0.2)).soundClass)
    }

    @Test
    fun silenceLabelGivesSilence() {
        assertEquals(SoundClass.SILENCE, LabelMapper.classify(mapOf("Silence" to 0.95)).soundClass)
    }
}
