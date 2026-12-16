"""Tests for the multi-band WDRC compressor."""

import numpy as np
import pytest

from audiogram.audiogram import Audiogram
from dsp.audiogram_profile import prescribe
from dsp.multiband_compression import MultibandWDRCompressor


@pytest.fixture
def burgess_prescription():
    """LJ's audiogram → prescription."""
    audiogram = Audiogram.from_dict({
        "right_ear": {
            "thresholds": [
                {"freq_hz": 250, "db_hl": 35},
                {"freq_hz": 500, "db_hl": 50},
                {"freq_hz": 1000, "db_hl": 75},
                {"freq_hz": 2000, "db_hl": 80},
                {"freq_hz": 4000, "db_hl": 85},
                {"freq_hz": 6000, "db_hl": 90},
                {"freq_hz": 8000, "db_hl": 95},
            ]
        },
        "left_ear": {
            "thresholds": [
                {"freq_hz": 250, "db_hl": 45},
                {"freq_hz": 500, "db_hl": 55},
                {"freq_hz": 1000, "db_hl": 75},
                {"freq_hz": 2000, "db_hl": 80},
                {"freq_hz": 4000, "db_hl": 85},
                {"freq_hz": 6000, "db_hl": 95},
                {"freq_hz": 8000, "db_hl": 100},
            ]
        },
    })
    return prescribe(audiogram)


class TestMultibandWDRCompressor:
    def test_creates_correct_number_of_bands(self, burgess_prescription):
        mb = MultibandWDRCompressor(
            burgess_prescription, sample_rate=16000,
        )
        assert mb.band_count == 7  # 250, 500, 1000, 2000, 4000, 6000, 8000

    def test_process_does_not_change_shape(self, burgess_prescription):
        mb = MultibandWDRCompressor(burgess_prescription, sample_rate=16000)
        samples = np.random.randn(256).astype(np.float32) * 0.1
        out = mb.process(samples)
        assert out.shape == samples.shape
        assert out.dtype == np.float32

    def test_silence_stays_silent(self, burgess_prescription):
        mb = MultibandWDRCompressor(burgess_prescription, sample_rate=16000)
        silence = np.zeros(256, dtype=np.float32)
        out = mb.process(silence)
        assert np.allclose(out, 0.0, atol=1e-6)

    def test_preference_offsets_alter_output(self, burgess_prescription):
        """With a +10 dB offset at 1000 Hz, output should be louder."""
        mb_no_offset = MultibandWDRCompressor(
            burgess_prescription, sample_rate=16000,
        )
        mb_with_offset = MultibandWDRCompressor(
            burgess_prescription, sample_rate=16000,
            preference_offsets={1000: 10.0},
        )
        # Generate a 1 kHz tone.
        t = np.arange(256) / 16000.0
        tone = (0.05 * np.sin(2 * np.pi * 1000 * t)).astype(np.float32)

        out_no = mb_no_offset.process(tone)
        out_yes = mb_with_offset.process(tone)

        # The offset version should produce higher RMS.
        rms_no = np.sqrt(np.mean(out_no ** 2))
        rms_yes = np.sqrt(np.mean(out_yes ** 2))
        assert rms_yes > rms_no

    def test_describe_returns_all_bands(self, burgess_prescription):
        mb = MultibandWDRCompressor(burgess_prescription, sample_rate=16000)
        desc = mb.describe()
        assert len(desc) == mb.band_count
        for d in desc:
            assert "band" in d
            assert "gain_db" in d
            assert "ratio" in d

    def test_reset_does_not_error(self, burgess_prescription):
        mb = MultibandWDRCompressor(burgess_prescription, sample_rate=16000)
        mb.process(np.random.randn(256).astype(np.float32) * 0.1)
        mb.reset()  # Should not raise.

    def test_ear_selection(self, burgess_prescription):
        """Each ear mode should produce a valid compressor."""
        for ear in ("right", "left", "mean"):
            mb = MultibandWDRCompressor(
                burgess_prescription, sample_rate=16000, ear=ear,
            )
            assert mb.band_count > 0

    def test_invalid_ear_raises(self, burgess_prescription):
        with pytest.raises(ValueError):
            MultibandWDRCompressor(
                burgess_prescription, sample_rate=16000, ear="both",
            )
