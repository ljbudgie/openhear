"""Follow-up tests for the living-profile integration added in PR #107."""

import logging
from dataclasses import replace
from pathlib import Path

import numpy as np
import pytest

import dsp.pipeline as pipeline
from dsp.filters import Biquad
from dsp.living_profile_loader import load_living_profile
from dsp.multiband_compression import MultibandWDRCompressor
from dsp.output_safety import OutputSafetyLimiter
from dsp.profile_delta import ProfileDelta

PROFILE = Path(__file__).parent.parent / "audiogram" / "data" / "burgess_living_profile.json"


def _profile(context: str | None = None):
    cfg = load_living_profile(PROFILE)
    if context is not None:
        cfg.active_context_name = context
    return cfg


def _multiband(chain) -> MultibandWDRCompressor:
    stages = [s for s in chain if isinstance(s, MultibandWDRCompressor)]
    assert len(stages) == 1
    return stages[0]


def _ratios(chain) -> list[float]:
    return [band["ratio"] for band in _multiband(chain).describe()]


def _prescription_ratios() -> list[float]:
    cfg = _profile()
    plain = MultibandWDRCompressor(cfg.prescription, sample_rate=16000, ear="mean")
    return [band["ratio"] for band in plain.describe()]


class TestContextRatioReachesMultiband:
    def test_profile_ratios_match_claude_summary_contexts(self):
        cfg = _profile()
        assert cfg.contexts["noisy_environment"].compression_ratio_override == 2.5
        assert cfg.contexts["home_quiet"].compression_ratio_override == 1.8
        assert cfg.preferred_compression_ratio == 2.0

    def test_default_context_equal_to_preferred_keeps_prescription_ratios(self):
        # quiet_conversation overrides to 2.0, the preferred ratio, so scale is 1.
        chain = pipeline.build_dsp_chain(living_profile=_profile())
        assert _ratios(chain) == pytest.approx(_prescription_ratios())

    def test_noisy_environment_tightens_every_band(self):
        base = _prescription_ratios()
        chain = pipeline.build_dsp_chain(
            living_profile=_profile(), context_name="noisy_environment"
        )
        expected = [max(1.0, r * 2.5 / 2.0) for r in base]
        assert _ratios(chain) == pytest.approx(expected)
        assert all(got > b for got, b in zip(_ratios(chain), base))

    def test_home_quiet_relaxes_every_band(self):
        base = _prescription_ratios()
        chain = pipeline.build_dsp_chain(living_profile=_profile(), context_name="home_quiet")
        expected = [max(1.0, r * 1.8 / 2.0) for r in base]
        assert _ratios(chain) == pytest.approx(expected)
        assert all(got < b for got, b in zip(_ratios(chain), base))

    def test_band_shape_is_preserved(self):
        noisy = _ratios(
            pipeline.build_dsp_chain(living_profile=_profile(), context_name="noisy_environment")
        )
        quiet = _ratios(
            pipeline.build_dsp_chain(living_profile=_profile(), context_name="home_quiet")
        )
        # Every band keeps the same proportion between the two contexts.
        proportions = [n / q for n, q in zip(noisy, quiet)]
        assert proportions == pytest.approx([2.5 / 1.8] * len(proportions))

    def test_noisy_and_home_produce_different_audio(self):
        t = np.arange(256) / 16000.0
        loud = (0.8 * np.sin(2 * np.pi * 1000 * t)).astype(np.float32)

        def run(context):
            mb = _multiband(
                pipeline.build_dsp_chain(living_profile=_profile(), context_name=context)
            )
            out = [mb.process(loud) for _ in range(20)][-1]
            return float(np.sqrt(np.mean(out**2)))

        assert run("noisy_environment") != pytest.approx(run("home_quiet"))

    def test_ratio_never_below_linear(self):
        mb = MultibandWDRCompressor(
            _profile().prescription,
            sample_rate=16000,
            ratio_scale=0.01,
        )
        assert all(b["ratio"] >= 1.0 for b in mb.describe())

    def test_non_positive_scale_rejected(self):
        with pytest.raises(ValueError):
            MultibandWDRCompressor(_profile().prescription, sample_rate=16000, ratio_scale=0.0)

    def test_bounded_delta_ratio_reaches_multiband(self):
        base = _prescription_ratios()
        delta = ProfileDelta(compression_ratio_delta=-0.3)
        chain = pipeline.build_dsp_chain(
            living_profile=_profile(),
            context_name="home_quiet",
            delta=delta,
        )
        expected = [max(1.0, r * 1.8 / 2.0 - 0.3) for r in base]
        assert _ratios(chain) == pytest.approx(expected)


class TestContextLogDoesNotPrintRatio:
    def test_log_omits_profile_compression_ratio(self, caplog):
        with caplog.at_level(logging.INFO, logger="dsp.pipeline"):
            pipeline.build_dsp_chain(living_profile=_profile(), context_name="noisy_environment")
        lines = [
            r.getMessage() for r in caplog.records if "Context overrides applied" in r.getMessage()
        ]
        assert lines
        assert "override set" in lines[0]
        assert "2.5" not in lines[0]
        assert "comp_ratio=" not in lines[0]


class TestMusicTrebleBoost:
    def _shelves(self, chain):
        return [s for s in chain if isinstance(s, Biquad)]

    def test_music_context_adds_high_shelf_before_limiter(self):
        chain = pipeline.build_dsp_chain(living_profile=_profile(), context_name="music")
        shelves = self._shelves(chain)
        assert len(shelves) == 1
        assert isinstance(chain[-1], OutputSafetyLimiter)
        assert chain.index(shelves[0]) < len(chain) - 1

    def test_other_contexts_add_no_shelf(self):
        for context in ("quiet_conversation", "noisy_environment", "home_quiet"):
            chain = pipeline.build_dsp_chain(living_profile=_profile(), context_name=context)
            assert self._shelves(chain) == []

    def test_zero_boost_adds_no_shelf(self):
        cfg = replace(_profile("music"), music_mode_treble_boost_db=0.0)
        assert self._shelves(pipeline.build_dsp_chain(living_profile=cfg)) == []

    def test_shelf_lifts_treble_more_than_bass(self):
        chain = pipeline.build_dsp_chain(living_profile=_profile(), context_name="music")
        shelf = self._shelves(chain)[0]
        sr = 16000
        t = np.arange(sr) / sr

        def gain_db(freq):
            tone = (0.05 * np.sin(2 * np.pi * freq * t)).astype(np.float32)
            out = shelf.process(tone)[sr // 2 :]
            ref = tone[sr // 2 :]
            return 20 * np.log10(np.sqrt(np.mean(out**2)) / np.sqrt(np.mean(ref**2)))

        assert gain_db(7000) > gain_db(250) + 2.0
        assert gain_db(7000) == pytest.approx(3.0, abs=0.5)

    def test_boost_is_clamped(self):
        cfg = replace(_profile("music"), music_mode_treble_boost_db=40.0)
        shelf = self._shelves(pipeline.build_dsp_chain(living_profile=cfg))[0]
        sr = 16000
        t = np.arange(sr) / sr
        tone = (0.01 * np.sin(2 * np.pi * 7900 * t)).astype(np.float32)
        out = shelf.process(tone)[sr // 2 :]
        gain = 20 * np.log10(np.sqrt(np.mean(out**2)) / np.sqrt(np.mean(tone[sr // 2 :] ** 2)))
        assert gain < pipeline.MUSIC_TREBLE_BOOST_LIMIT_DB + 0.5


class TestFatigueAwareGate:
    def test_profile_fatigue_aware_false_blocks_fatigue(self, monkeypatch):
        calls = []

        def fake(path=None):
            calls.append(path)
            return ProfileDelta(compression_ratio_delta=-0.2)

        monkeypatch.setattr("dsp.fatigue.fatigue_delta_from_file", fake)
        delta = pipeline._resolve_runtime_delta(fatigue_enabled=True, fatigue_allowed=False)
        assert calls == []
        assert delta.is_identity()

    def test_fatigue_allowed_by_default(self, monkeypatch):
        monkeypatch.setattr(
            "dsp.fatigue.fatigue_delta_from_file",
            lambda path=None: ProfileDelta(compression_ratio_delta=-0.2),
        )
        delta = pipeline._resolve_runtime_delta(fatigue_enabled=True)
        assert not delta.is_identity()


def test_run_pipeline_honours_profile_fatigue_aware(monkeypatch):
    """run_pipeline passes the profile's fatigue_aware flag to the delta resolver."""

    seen = {}

    def fake_resolve(**kwargs):
        seen.update(kwargs)
        raise RuntimeError("stop after resolving the delta")

    monkeypatch.setattr(pipeline, "_resolve_runtime_delta", fake_resolve)
    cfg = replace(_profile(), fatigue_aware=False)
    monkeypatch.setattr(pipeline, "load_living_profile", lambda path: cfg)
    with pytest.raises(RuntimeError):
        pipeline.run_pipeline(living_profile_path="unused.json", fatigue_enabled=True)
    assert seen["fatigue_allowed"] is False

    cfg_on = replace(_profile(), fatigue_aware=True)
    monkeypatch.setattr(pipeline, "load_living_profile", lambda path: cfg_on)
    with pytest.raises(RuntimeError):
        pipeline.run_pipeline(living_profile_path="unused.json", fatigue_enabled=True)
    assert seen["fatigue_allowed"] is True
