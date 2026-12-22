package org.openhear.companion.core

/**
 * One window of YAMNet scores in, at most one packet out.
 * Joins the label mapping, the gate and the packet builder.
 */
class AlertPipeline(
    private val gate: AlertGate = AlertGate(),
    var intensity: Int = WristbandPacket.DEFAULT_INTENSITY,
) {
    fun reset() = gate.reset()

    /** Returns the packet to send, or null when nothing should be sent. */
    fun process(scoresByLabel: Map<String, Double>, nowMs: Long): AlertOutcome {
        val classification = LabelMapper.classify(scoresByLabel)
        val decision = gate.decide(classification, nowMs)
        val packet = if (decision.shouldFire) {
            WristbandPacket.forClass(classification.soundClass, intensity)
        } else {
            null
        }
        return AlertOutcome(classification, decision, packet)
    }
}

data class AlertOutcome(
    val classification: Classification,
    val decision: GateDecision,
    val packet: ByteArray?,
) {
    override fun equals(other: Any?): Boolean =
        other is AlertOutcome && classification == other.classification &&
            decision == other.decision &&
            ((packet == null && other.packet == null) ||
                (packet != null && other.packet != null && packet.contentEquals(other.packet)))

    override fun hashCode(): Int =
        31 * (31 * classification.hashCode() + decision.hashCode()) + (packet?.contentHashCode() ?: 0)
}
