package org.openhear.companion.core

/**
 * The ten canonical OpenHear wristband sound classes.
 *
 * Ids match stream/haptic_mapper.py (SOUND_PROFILES). For every class the
 * pattern id is the same number as the sound class id.
 */
enum class SoundClass(val key: String, val id: Int) {
    SILENCE("silence", 0),
    VOICE("voice", 1),
    DOORBELL("doorbell", 2),
    ALARM("alarm", 3),
    DOG("dog", 4),
    TRAFFIC("traffic", 5),
    MEDIA("media", 6),
    KNOCK("knock", 7),
    BABY_CRY("baby_cry", 8),
    PHONE("phone", 9);

    /** Pattern id sent in byte 2 of the packet. Same as the class id. */
    val patternId: Int get() = id

    companion object {
        fun fromKey(key: String): SoundClass? = entries.firstOrNull { it.key == key }
        fun fromId(id: Int): SoundClass? = entries.firstOrNull { it.id == id }
    }
}
