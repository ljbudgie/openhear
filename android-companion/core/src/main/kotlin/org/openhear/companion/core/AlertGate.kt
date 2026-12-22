package org.openhear.companion.core

/**
 * Decides whether a classified window becomes a wristband alert.
 *
 * Follows stream/haptic_policy.py (HapticPolicy) and the shipped runtime
 * stream/wristband_runtime.py:
 *
 *  1. confidence gate: below 0.6 is held back (PolicyConfig.min_confidence);
 *  2. per-class cooldown ("refractory"): after a class fires it stays quiet
 *     for its window, so one event is one alert;
 *  3. silence never fires.
 *
 * Cooldowns in milliseconds, from _DEFAULT_REFRACTORY_MS: alarm 800,
 * doorbell 1200, voice 1000, dog 1500, traffic 2000, media 3000. Classes not
 * listed use the fallback of 1500.
 *
 * Difference from the Mac runtime, stated plainly: in haptic_policy.py the
 * PRIORITY table lists only silence, media, traffic, dog, voice, doorbell and
 * alarm. Knock, baby_cry and phone are missing, so priority_of() returns 0 for
 * them and HapticPolicy treats them as "not_actionable". This companion lets
 * all nine non-silence classes fire, because the task asks for the canonical
 * classes 0 to 9 and the v2 firmware plays a pattern for each of them. Knock,
 * baby_cry and phone use the 1500 ms fallback cooldown. Whether the Mac
 * runtime should also fire them is a separate question for the Python code.
 *
 * Pure logic over a caller-supplied monotonic clock in milliseconds, so it is
 * deterministic and unit-testable.
 */
class AlertGate(
    val minConfidence: Double = DEFAULT_MIN_CONFIDENCE,
    private val cooldownMs: Map<SoundClass, Long> = DEFAULT_COOLDOWNS,
    private val fallbackCooldownMs: Long = FALLBACK_COOLDOWN_MS,
    /**
     * When true, knock, baby_cry and phone never fire, exactly as the current
     * Mac runtime behaves. Off by default.
     */
    private val matchMacPriorityTable: Boolean = false,
) {
    private val lastFireMs = HashMap<SoundClass, Long>()

    fun cooldownFor(soundClass: SoundClass): Long = cooldownMs[soundClass] ?: fallbackCooldownMs

    fun reset() = lastFireMs.clear()

    fun decide(classification: Classification, nowMs: Long): GateDecision {
        val cls = classification.soundClass
        if (cls == SoundClass.SILENCE) return GateDecision(false, "silence")
        if (matchMacPriorityTable && cls in MAC_UNLISTED) return GateDecision(false, "not_actionable")
        if (classification.confidence < minConfidence) return GateDecision(false, "low_confidence")
        val last = lastFireMs[cls]
        if (last != null && nowMs - last < cooldownFor(cls)) return GateDecision(false, "cooldown")
        lastFireMs[cls] = nowMs
        return GateDecision(true, "fire")
    }

    companion object {
        const val DEFAULT_MIN_CONFIDENCE = 0.6
        const val FALLBACK_COOLDOWN_MS = 1500L
        val DEFAULT_COOLDOWNS: Map<SoundClass, Long> = mapOf(
            SoundClass.ALARM to 800L,
            SoundClass.DOORBELL to 1200L,
            SoundClass.VOICE to 1000L,
            SoundClass.DOG to 1500L,
            SoundClass.TRAFFIC to 2000L,
            SoundClass.MEDIA to 3000L,
        )
        val MAC_UNLISTED: Set<SoundClass> = setOf(SoundClass.KNOCK, SoundClass.BABY_CRY, SoundClass.PHONE)
    }
}

data class GateDecision(val shouldFire: Boolean, val reason: String)
