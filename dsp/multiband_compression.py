"""
multiband_compression.py – audiogram-driven multi-band WDRC for OpenHear.

The standard single-band WDRC applies one compression ratio across all
frequencies.  For a sloping hearing loss like LJ's (30→95 dB HL right ear),
that means either under-compressing the highs or over-compressing the lows.

This module splits the signal into frequency bands aligned with audiometric
points, applies independent WDRC per band (each with its own ratio, knee,
and gain derived from the audiogram prescription), then recombines.  The
crossover uses the existing biquad filter bank (Linkwitz–Riley topology for
flat magnitude sum).

Design choices:
  - 6-band split: 250, 500, 1000, 2000, 4000, 8000 Hz crossovers.
    Matches PRESCRIPTION_FREQUENCIES_HZ from audiogram_profile.py.
  - Linkwitz–Riley (LR4) crossovers: two cascaded Butterworth 2nd-order
    filters per edge.  Magnitude-complementary, phase-matched at crossover.
  - Per-band gain from the prescription's insertion gain table.
  - Per-band WDRC ratio and knee from the prescription.
  - Band recombination is a simple sum — LR4 guarantees flat response.
  - Block-based processing: same 256-sample blocks as the pipeline.

Sovereignty note: all parameters are derived locally from the person's own
audiogram.  No network call, no cloud, no telemetry.

References:
  - Kates, J.M. (2008). Digital Hearing Aids. §5.4 Multiband compression.
  - Linkwitz, S.H. (1976). Active crossover networks for noncoincident
    drivers. JAES 24(1).
"""

from __future__ import annotations

import math
from dataclasses import dataclass

import numpy as np

from dsp.audiogram_profile import BandPrescription, Prescription
from dsp.compression import WDRCompressor
from dsp.filters import Biquad, BiquadCoeffs

# ── Linkwitz–Riley crossover helpers ─────────────────────────────────────

def _butterworth_lp(freq_hz: float, sample_rate: float) -> BiquadCoeffs:
    """2nd-order Butterworth low-pass coefficients."""
    w0 = 2.0 * math.pi * freq_hz / sample_rate
    cos_w0 = math.cos(w0)
    sin_w0 = math.sin(w0)
    alpha = sin_w0 / (2.0 * math.sqrt(2.0))  # Q = 1/sqrt(2) for Butterworth

    b0 = (1.0 - cos_w0) / 2.0
    b1 = 1.0 - cos_w0
    b2 = (1.0 - cos_w0) / 2.0
    a0 = 1.0 + alpha
    a1 = -2.0 * cos_w0
    a2 = 1.0 - alpha
    return BiquadCoeffs.from_unnormalised(b0, b1, b2, a0, a1, a2)


def _butterworth_hp(freq_hz: float, sample_rate: float) -> BiquadCoeffs:
    """2nd-order Butterworth high-pass coefficients."""
    w0 = 2.0 * math.pi * freq_hz / sample_rate
    cos_w0 = math.cos(w0)
    sin_w0 = math.sin(w0)
    alpha = sin_w0 / (2.0 * math.sqrt(2.0))

    b0 = (1.0 + cos_w0) / 2.0
    b1 = -(1.0 + cos_w0)
    b2 = (1.0 + cos_w0) / 2.0
    a0 = 1.0 + alpha
    a1 = -2.0 * cos_w0
    a2 = 1.0 - alpha
    return BiquadCoeffs.from_unnormalised(b0, b1, b2, a0, a1, a2)


def _lr4_lowpass(freq_hz: float, sample_rate: float) -> list[Biquad]:
    """Linkwitz–Riley 4th-order low-pass: two cascaded Butterworth 2nd-order."""
    coeffs = _butterworth_lp(freq_hz, sample_rate)
    return [Biquad(coeffs), Biquad(coeffs)]


def _lr4_highpass(freq_hz: float, sample_rate: float) -> list[Biquad]:
    """Linkwitz–Riley 4th-order high-pass: two cascaded Butterworth 2nd-order."""
    coeffs = _butterworth_hp(freq_hz, sample_rate)
    return [Biquad(coeffs), Biquad(coeffs)]


# ── Band descriptor ──────────────────────────────────────────────────────

@dataclass
class _Band:
    """One frequency band with its crossover filters, gain, and compressor."""
    label: str
    low_filters: list[Biquad]   # HP crossover chain (empty for lowest band)
    high_filters: list[Biquad]  # LP crossover chain (empty for highest band)
    gain_linear: float
    compressor: WDRCompressor


# ── Multi-band compressor ────────────────────────────────────────────────

class MultibandWDRCompressor:
    """Audiogram-driven multi-band WDRC processor.

    Splits the input into frequency bands at crossover points matching the
    audiometric frequencies, applies per-band gain and WDRC compression
    derived from the person's prescription, and sums the bands back together.

    Args:
        prescription: A :class:`~dsp.audiogram_profile.Prescription` with
            per-frequency gains, ratios, and knees for one or both ears.
        sample_rate: Audio sample rate in Hz.
        attack_s: WDRC envelope attack time constant.
        release_s: WDRC envelope release time constant.
        ear: Which ear's prescription to use: ``"right"``, ``"left"``,
            or ``"mean"`` (average of both — appropriate for mono output).
        preference_offsets: Optional dict of ``{freq_hz: offset_db}`` from
            the living profile's preference layer.  Added to the
            prescription gain per band.
        ratio_scale: Multiplier applied to every band's prescription
            ratio.  Used to carry a context's ``compression_ratio_override``
            into the multi-band compressor while keeping the per-band shape
            of the prescription.  ``1.0`` (the default) leaves the
            prescription ratios unchanged.
        ratio_offset: Value added to every band's ratio after scaling, for
            the bounded compression-ratio delta from per-contact or
            fatigue bias.  ``0.0`` (the default) adds nothing.

    Each band's final ratio is ``max(1.0, prescription_ratio * ratio_scale
    + ratio_offset)``, so it never drops below linear (1:1).
    """

    def __init__(
        self,
        prescription: Prescription,
        sample_rate: int,
        attack_s: float = 0.005,
        release_s: float = 0.050,
        ear: str = "mean",
        preference_offsets: dict[int, float] | None = None,
        ratio_scale: float = 1.0,
        ratio_offset: float = 0.0,
    ) -> None:
        if ratio_scale <= 0.0:
            raise ValueError(f"ratio_scale must be positive, got {ratio_scale}")
        self._sample_rate = sample_rate
        self._ratio_scale = float(ratio_scale)
        self._ratio_offset = float(ratio_offset)
        self._bands: list[_Band] = []

        # Merge prescription data for the selected ear(s).
        band_data = self._merge_bands(prescription, ear)

        # Crossover frequencies (between adjacent bands).
        sorted_freqs = sorted(band_data.keys())
        crossover_freqs = [
            math.sqrt(sorted_freqs[i] * sorted_freqs[i + 1])
            for i in range(len(sorted_freqs) - 1)
        ]

        for idx, freq in enumerate(sorted_freqs):
            bp = band_data[freq]

            # Apply preference offset if present.
            gain_db = bp.gain_db
            if preference_offsets and freq in preference_offsets:
                gain_db += preference_offsets[freq]

            # Build crossover filter chains.
            low_filters: list[Biquad] = []
            high_filters: list[Biquad] = []

            if idx > 0:
                # High-pass at the lower crossover frequency.
                low_filters = _lr4_highpass(crossover_freqs[idx - 1], sample_rate)
            if idx < len(sorted_freqs) - 1:
                # Low-pass at the upper crossover frequency.
                high_filters = _lr4_lowpass(crossover_freqs[idx], sample_rate)

            self._bands.append(_Band(
                label=f"{freq} Hz",
                low_filters=low_filters,
                high_filters=high_filters,
                gain_linear=10.0 ** (gain_db / 20.0),
                compressor=WDRCompressor(
                    sample_rate=sample_rate,
                    ratio=max(1.0, bp.ratio * self._ratio_scale + self._ratio_offset),
                    knee_dbfs=bp.knee_dbfs,
                    attack_s=attack_s,
                    release_s=release_s,
                ),
            ))

    @staticmethod
    def _merge_bands(
        prescription: Prescription,
        ear: str,
    ) -> dict[int, BandPrescription]:
        """Return a {freq: BandPrescription} dict for the requested ear."""
        if ear == "right":
            return {b.freq_hz: b for b in prescription.right}
        if ear == "left":
            return {b.freq_hz: b for b in prescription.left}
        if ear == "mean":
            right_map = {b.freq_hz: b for b in prescription.right}
            left_map = {b.freq_hz: b for b in prescription.left}
            merged: dict[int, BandPrescription] = {}
            all_freqs = sorted(set(right_map) | set(left_map))
            for f in all_freqs:
                r = right_map.get(f)
                l_ = left_map.get(f)
                if r and l_:
                    merged[f] = BandPrescription(
                        freq_hz=f,
                        threshold_db_hl=(r.threshold_db_hl + l_.threshold_db_hl) / 2,
                        gain_db=(r.gain_db + l_.gain_db) / 2,
                        ratio=(r.ratio + l_.ratio) / 2,
                        knee_dbfs=(r.knee_dbfs + l_.knee_dbfs) / 2,
                    )
                elif r:
                    merged[f] = r
                elif l_:
                    merged[f] = l_
            return merged
        raise ValueError(f"ear must be 'right', 'left', or 'mean', got {ear!r}")

    def process(self, samples: np.ndarray) -> np.ndarray:
        """Split → per-band gain + WDRC → recombine.

        Args:
            samples: 1-D float32 array of normalised PCM samples.

        Returns:
            Processed float32 array of the same shape.
        """
        samples = samples.astype(np.float32, copy=False)
        output = np.zeros_like(samples)

        for band in self._bands:
            # Isolate this frequency band.
            band_signal = samples.copy()
            for filt in band.low_filters:
                band_signal = filt.process(band_signal)
            for filt in band.high_filters:
                band_signal = filt.process(band_signal)

            # Apply prescription gain.
            band_signal = band_signal * band.gain_linear

            # Apply per-band WDRC.
            band_signal = band.compressor.process(band_signal)

            # Sum into output.
            output += band_signal

        return output.astype(np.float32)

    def reset(self) -> None:
        """Reset all band compressors and crossover filter states."""
        for band in self._bands:
            band.compressor.reset()
            for f in band.low_filters:
                f.reset()
            for f in band.high_filters:
                f.reset()

    @property
    def band_count(self) -> int:
        return len(self._bands)

    def describe(self) -> list[dict]:
        """Return a human-readable summary of each band's settings."""
        return [
            {
                "band": b.label,
                "gain_db": round(20.0 * math.log10(max(b.gain_linear, 1e-10)), 1),
                "ratio": b.compressor.ratio,
                "knee_dbfs": b.compressor.knee_dbfs,
            }
            for b in self._bands
        ]
