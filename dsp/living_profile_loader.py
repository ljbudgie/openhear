"""
living_profile_loader.py – load a Living Hearing Profile into DSP parameters.

The Living Hearing Profile (openhear-living-profile-v1) is the person's
sovereign, versioned hearing record.  It extends the basic audiogram with:

  - **Preference layer** — per-frequency loudness offsets, comfort ceiling,
    preferred compression ratio, music mode, fatigue awareness.
  - **Context map** — situational listening presets (quiet, noisy, music,
    clinical, transport, etc.) each with noise reduction, beamforming,
    voice clarity, and compression overrides.
  - **Haptic layer** — sound-class weights for the wristband.
  - **History** — append-only change log with SHA-256 commitments.

This module loads the full profile and returns a structured object the
pipeline can use to configure every DSP stage — not just the audiogram
gains, but the preference offsets, the active context's parameters, and
the comfort/safety constraints.

Sovereignty note: the profile is loaded from a local file.  No network
call is made.  The file path is logged so the user can inspect exactly
which profile is driving the DSP chain.
"""

from __future__ import annotations

import json
import logging
from dataclasses import dataclass, field
from pathlib import Path

from audiogram.audiogram import Audiogram
from dsp.audiogram_profile import Prescription, prescribe

logger = logging.getLogger(__name__)


@dataclass
class ContextPreset:
    """A single situational listening preset from the context map."""
    name: str
    label: str = ""
    noise_reduction_aggressiveness: float = 0.5
    beamforming_enabled: bool = False
    voice_clarity_gain: float = 1.5
    compression_ratio_override: float | None = None
    notes: str = ""


@dataclass
class LivingProfileConfig:
    """Structured DSP configuration derived from a Living Hearing Profile.

    This bundles everything the pipeline needs to configure itself from
    the person's full profile, not just the basic audiogram.

    Attributes:
        prescription: Per-frequency gains, ratios, and knees from the
            audiogram's clinical core.
        preference_offsets_right: Per-frequency dB offsets for the right ear
            from the preference layer.
        preference_offsets_left: Per-frequency dB offsets for the left ear
            from the preference layer.
        comfort_ceiling_db_spl: Maximum comfortable output level.
        preferred_compression_ratio: User's preferred base compression ratio.
        music_mode_treble_boost_db: Extra treble for music mode.
        voice_enhancement_enabled: Whether voice clarity is wanted.
        fatigue_aware: Whether fatigue-aware DSP bias is desired.
        contexts: Available context presets from the context map.
        active_context_name: The currently active context.
        subject: The person's name (for logging/sovereignty).
    """
    prescription: Prescription
    preference_offsets_right: dict[int, float] = field(default_factory=dict)
    preference_offsets_left: dict[int, float] = field(default_factory=dict)
    comfort_ceiling_db_spl: float = 85.0
    preferred_compression_ratio: float = 2.0
    music_mode_treble_boost_db: float = 3.0
    voice_enhancement_enabled: bool = True
    fatigue_aware: bool = True
    contexts: dict[str, ContextPreset] = field(default_factory=dict)
    active_context_name: str = "quiet_conversation"
    subject: str = ""

    @property
    def active_context(self) -> ContextPreset | None:
        """Return the currently active context preset, or None."""
        return self.contexts.get(self.active_context_name)

    def preference_offsets_mean(self) -> dict[int, float]:
        """Return the mean of left and right preference offsets per frequency."""
        all_freqs = sorted(
            set(self.preference_offsets_right) | set(self.preference_offsets_left)
        )
        result: dict[int, float] = {}
        for f in all_freqs:
            r = self.preference_offsets_right.get(f, 0.0)
            l_ = self.preference_offsets_left.get(f, 0.0)
            result[f] = (r + l_) / 2.0
        return result

    def context_names(self) -> list[str]:
        """Return all available context names."""
        return list(self.contexts.keys())


def _parse_offsets(offset_list: list[dict]) -> dict[int, float]:
    """Parse a list of {freq_hz, offset_db} dicts into a {freq: offset} map."""
    result: dict[int, float] = {}
    for entry in offset_list:
        freq = entry.get("freq_hz")
        offset = entry.get("offset_db", 0.0)
        if freq is not None:
            result[int(freq)] = float(offset)
    return result


def _parse_context(ctx_dict: dict) -> ContextPreset:
    """Parse a single context dict from the JSON profile."""
    return ContextPreset(
        name=ctx_dict.get("name", "unknown"),
        label=ctx_dict.get("label", ""),
        noise_reduction_aggressiveness=ctx_dict.get("noise_reduction_aggressiveness", 0.5),
        beamforming_enabled=ctx_dict.get("beamforming_enabled", False),
        voice_clarity_gain=ctx_dict.get("voice_clarity_gain", 1.5),
        compression_ratio_override=ctx_dict.get("compression_ratio_override"),
        notes=ctx_dict.get("notes", ""),
    )


def load_living_profile(path: str | Path) -> LivingProfileConfig:
    """Load a Living Hearing Profile JSON and return a DSP configuration.

    Args:
        path: Path to an openhear-living-profile-v1 JSON file.

    Returns:
        A :class:`LivingProfileConfig` with the full set of DSP parameters
        derived from the clinical core, preference layer, and context map.

    Raises:
        FileNotFoundError: If the file doesn't exist.
        ValueError: If the file isn't a valid living profile.
    """
    path = Path(path)
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)

    # Validate schema.
    schema = data.get("schema", data.get("format_version", ""))
    if "living-profile" not in schema and "living_profile" not in schema:
        raise ValueError(
            f"Expected openhear-living-profile-v1, got schema={schema!r}. "
            f"Use the basic audiogram loader for openhear-audiogram-v1 files."
        )

    subject = data.get("subject", "unknown")
    logger.info("Loading Living Hearing Profile for: %s", subject)
    logger.info("Profile path: %s", path)

    # ── Clinical core → Audiogram → Prescription ──────────────────────
    clinical = data.get("clinical_core", {})
    audiogram = Audiogram.from_dict({
        "right_ear": clinical.get("right_ear", {}),
        "left_ear": clinical.get("left_ear", {}),
    })
    prescription = prescribe(audiogram)
    logger.info("Prescription derived from clinical core (method: %s)", prescription.method)

    # ── Preference layer ──────────────────────────────────────────────
    pref = data.get("preference_layer", {})
    loudness = pref.get("loudness_growth", {})

    offsets_right = _parse_offsets(loudness.get("right_ear", []))
    offsets_left = _parse_offsets(loudness.get("left_ear", []))

    if offsets_right or offsets_left:
        logger.info(
            "Preference offsets loaded — right: %s, left: %s",
            {k: f"{v:+.0f} dB" for k, v in offsets_right.items()},
            {k: f"{v:+.0f} dB" for k, v in offsets_left.items()},
        )

    comfort_ceiling = pref.get("comfort_ceiling_db_spl", 85.0)
    preferred_ratio = pref.get("preferred_compression_ratio", 2.0)
    music_treble = pref.get("music_mode_treble_boost_db", 3.0)
    voice_enabled = pref.get("voice_enhancement_enabled", True)
    fatigue_aware = pref.get("fatigue_aware", True)

    # ── Context map ───────────────────────────────────────────────────
    ctx_map = data.get("context_map", {})
    contexts: dict[str, ContextPreset] = {}
    for ctx_dict in ctx_map.get("contexts", []):
        ctx = _parse_context(ctx_dict)
        contexts[ctx.name] = ctx

    active_context = ctx_map.get("active_context", "quiet_conversation")
    logger.info(
        "Context map loaded — %d contexts, active: %s",
        len(contexts),
        active_context,
    )

    return LivingProfileConfig(
        prescription=prescription,
        preference_offsets_right=offsets_right,
        preference_offsets_left=offsets_left,
        comfort_ceiling_db_spl=comfort_ceiling,
        preferred_compression_ratio=preferred_ratio,
        music_mode_treble_boost_db=music_treble,
        voice_enhancement_enabled=voice_enabled,
        fatigue_aware=fatigue_aware,
        contexts=contexts,
        active_context_name=active_context,
        subject=subject,
    )
