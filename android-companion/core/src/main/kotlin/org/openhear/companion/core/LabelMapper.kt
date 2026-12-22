package org.openhear.companion.core

/**
 * Maps YAMNet labels to OpenHear sound classes.
 *
 * A direct port of stream/sound_classifier.py (map_label_to_sound_key and
 * classify_scores), so the Android companion groups the 521 YAMNet labels
 * exactly as the Mac path does:
 *
 *  - whole-word keyword matching for voice, doorbell, alarm, dog, media,
 *    knock, baby_cry and phone;
 *  - traffic is an allowlist of six labels (horns, reversing beeps, skidding,
 *    tyre squeal, train horn), not a keyword match;
 *  - "Telephone dialing, DTMF" is excluded;
 *  - the highest-scoring mapped label wins the window;
 *  - a winning score below 0.20, or a winning "Silence" label, gives silence.
 */
object LabelMapper {
    /** Same as DEFAULT_MIN_CONFIDENCE in stream/sound_classifier.py. */
    const val CLASSIFIER_MIN_CONFIDENCE = 0.20

    private val labelKeywords: List<Pair<String, List<String>>> = listOf(
        "voice" to listOf(
            "speech", "conversation", "narration",
            "male speaking", "female speaking", "child speech",
        ),
        "doorbell" to listOf("doorbell", "ding-dong"),
        "alarm" to listOf(
            "alarm", "siren", "smoke detector", "fire alarm",
            "alarm clock", "buzzer", "emergency vehicle",
        ),
        "dog" to listOf("dog", "bark", "bow-wow", "howl"),
        "media" to listOf("music", "television", "radio", "podcast", "video game music"),
        "knock" to listOf("knock"),
        "baby_cry" to listOf("baby cry", "infant cry", "crying baby"),
        "phone" to listOf("telephone", "ringtone", "phone ringing", "telephone bell"),
    )

    /** TRAFFIC_ALLOWLIST in stream/sound_classifier.py, lower-cased. */
    val trafficLabels: Set<String> = setOf(
        "vehicle horn, car horn, honking",
        "skidding",
        "tire squeal",
        "air horn, truck horn",
        "reversing beeps",
        "train horn",
    )

    private val excludedLabels: Set<String> = setOf("telephone dialing, dtmf")

    private fun wholeWordMatch(keyword: String, label: String): Boolean =
        Regex("\\b" + Regex.escape(keyword) + "\\b", RegexOption.IGNORE_CASE).containsMatchIn(label)

    /** Returns the sound class key for one YAMNet label, or null if unmapped. */
    fun mapLabel(label: String): String? {
        val normalised = label.lowercase().trim()
        if (normalised in excludedLabels) return null
        if (normalised in trafficLabels) return "traffic"
        for ((soundKey, keywords) in labelKeywords) {
            if (keywords.any { wholeWordMatch(it, normalised) }) return soundKey
        }
        if (wholeWordMatch("silence", normalised)) return "silence"
        return null
    }

    /**
     * Aggregates one window of label scores into a single class, as
     * classify_scores() does. [scores] maps YAMNet label to score.
     */
    fun classify(
        scores: Map<String, Double>,
        minConfidence: Double = CLASSIFIER_MIN_CONFIDENCE,
    ): Classification {
        var bestSound = "silence"
        var bestScore = 0.0
        var bestLabel = "silence"
        for ((label, score) in scores) {
            val key = mapLabel(label) ?: continue
            if (score > bestScore) {
                bestSound = key
                bestScore = score
                bestLabel = label
            }
        }
        if (bestScore < minConfidence || bestSound == "silence") {
            return Classification(SoundClass.SILENCE, 0.0, "silence")
        }
        val cls = SoundClass.fromKey(bestSound) ?: SoundClass.SILENCE
        return Classification(cls, bestScore, bestLabel)
    }
}

/** One window after mapping: the class, its score and the YAMNet label that won. */
data class Classification(
    val soundClass: SoundClass,
    val confidence: Double,
    val sourceLabel: String,
)
