"""Tests for the Living Hearing Profile loader."""

import json
import tempfile
from pathlib import Path

import pytest

from dsp.living_profile_loader import (
    LivingProfileConfig,
    load_living_profile,
)


@pytest.fixture
def burgess_profile_path():
    """Path to the actual LJ living profile in the repo."""
    return Path(__file__).parent.parent / "audiogram" / "data" / "burgess_living_profile.json"


class TestLoadLivingProfile:
    def test_loads_burgess_profile(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        assert isinstance(cfg, LivingProfileConfig)
        assert cfg.subject == "Lewis Burgess"

    def test_prescription_is_derived(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        assert cfg.prescription is not None
        # Should have gains for both ears.
        right_gains = cfg.prescription.gains_db("right")
        left_gains = cfg.prescription.gains_db("left")
        assert len(right_gains) > 0
        assert len(left_gains) > 0

    def test_preference_offsets_loaded(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        # LJ's profile has +4 dB at 1000 Hz.
        assert cfg.preference_offsets_right.get(1000) == 4.0
        assert cfg.preference_offsets_left.get(1000) == 4.0

    def test_contexts_loaded(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        assert len(cfg.contexts) >= 8
        assert "quiet_conversation" in cfg.contexts
        assert "noisy_environment" in cfg.contexts
        assert "music" in cfg.contexts

    def test_active_context_default(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        assert cfg.active_context_name == "quiet_conversation"
        ctx = cfg.active_context
        assert ctx is not None
        assert ctx.noise_reduction_aggressiveness == 0.3

    def test_context_switching(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        cfg.active_context_name = "noisy_environment"
        ctx = cfg.active_context
        assert ctx is not None
        assert ctx.noise_reduction_aggressiveness == 0.85
        assert ctx.beamforming_enabled is True
        assert ctx.voice_clarity_gain == 2.1

    def test_comfort_ceiling(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        assert cfg.comfort_ceiling_db_spl == 85.0

    def test_fatigue_aware(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        assert cfg.fatigue_aware is True

    def test_preference_offsets_mean(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        mean = cfg.preference_offsets_mean()
        # LJ has symmetric offsets, so mean should equal either side.
        assert mean.get(1000) == 4.0
        assert mean.get(8000) == -2.0

    def test_context_names(self, burgess_profile_path):
        cfg = load_living_profile(burgess_profile_path)
        names = cfg.context_names()
        assert "music" in names
        assert "phone_call" in names
        assert "transport" in names

    def test_invalid_schema_raises(self, tmp_path):
        bad = tmp_path / "bad.json"
        bad.write_text(json.dumps({"format_version": "openhear-audiogram-v1"}))
        with pytest.raises(ValueError, match="Expected openhear-living-profile-v1"):
            load_living_profile(bad)
