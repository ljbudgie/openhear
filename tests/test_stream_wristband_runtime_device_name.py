"""Tests for the ``--device-name`` option of ``stream/wristband_runtime.py``."""

from __future__ import annotations

import asyncio
import sys
import types

import numpy as np
import pytest

from stream.ble_haptic import OPENHEAR_DEVICE_NAME


class _StopLiveLoop(RuntimeError):
    pass


def _install_fakes(monkeypatch, wristband_runtime):
    """Stub sounddevice, YAMNet and the BLE client; return the client record list."""

    class _FakeInputStream:
        def __init__(self, **kwargs):
            self.reads = 0

        def __enter__(self):
            return self

        def __exit__(self, exc_type, exc, tb):
            return False

        def read(self, frame_samples):
            self.reads += 1
            if self.reads > 1:
                raise _StopLiveLoop("stop after one frame")
            return np.zeros((frame_samples, 1), dtype=np.float32), None

    class _FakeClassifier:
        def __init__(self, model, labels):
            pass

        def classify_window(self, samples, sample_rate):
            return types.SimpleNamespace(source_label="Knock", sound_key="knock", confidence=0.9)

    created = []

    class _FakeBLEClient:
        def __init__(self, **kwargs):
            self.kwargs = kwargs
            self.sent = []
            created.append(self)

        async def connect(self, *, timeout):
            pass

        async def disconnect(self):
            pass

        async def send_packet(self, packet):
            self.sent.append(packet)

    monkeypatch.setitem(
        sys.modules, "sounddevice", types.SimpleNamespace(InputStream=_FakeInputStream)
    )
    monkeypatch.setattr(wristband_runtime, "YamnetClassifier", _FakeClassifier)
    monkeypatch.setattr(wristband_runtime, "OpenHearBLEClient", _FakeBLEClient)
    return created


def _run_main_live(monkeypatch, wristband_runtime, audiogram_path, extra_args):
    monkeypatch.setattr(
        "sys.argv",
        [
            "wristband_runtime",
            "--audiogram",
            audiogram_path,
            "--model",
            "model.tflite",
            "--labels",
            "labels.csv",
            *extra_args,
        ],
    )
    with pytest.raises(_StopLiveLoop):
        wristband_runtime.main()


def test_device_name_openhear_v2_is_parsed_and_passed_to_ble_client(audiogram_path, monkeypatch):
    from stream import wristband_runtime

    created = _install_fakes(monkeypatch, wristband_runtime)
    _run_main_live(monkeypatch, wristband_runtime, audiogram_path, ["--device-name", "OpenHear-v2"])

    assert len(created) == 1
    assert created[0].kwargs == {"device_name": "OpenHear-v2"}


def test_device_name_defaults_to_openhear(audiogram_path, monkeypatch):
    """Without ``--device-name`` the runtime keeps the historical ``OpenHear`` name."""
    from stream import wristband_runtime

    created = _install_fakes(monkeypatch, wristband_runtime)
    _run_main_live(monkeypatch, wristband_runtime, audiogram_path, [])

    assert OPENHEAR_DEVICE_NAME == "OpenHear"
    assert created[0].kwargs == {"device_name": "OpenHear"}


def test_run_live_without_device_name_attribute_keeps_default(audiogram_path, monkeypatch):
    """Callers that build ``args`` themselves (without ``device_name``) still work."""
    from stream import wristband_runtime

    created = _install_fakes(monkeypatch, wristband_runtime)
    args = types.SimpleNamespace(
        audiogram=audiogram_path,
        comfort_scale=1.0,
        ear_strategy="worst",
        model="model.tflite",
        labels="labels.csv",
        phase2_target=None,
        phase2_progress=None,
        phase3_passive_log=False,
        phase3_recall_prompt=None,
        phase3_progress=None,
        phase3_environment="",
        phase3_user_response=None,
        phase3_reaction_time_ms=None,
        phase3_user_rating=None,
        scan_timeout=1.25,
    )

    with pytest.raises(_StopLiveLoop):
        asyncio.run(wristband_runtime._run_live(args))

    assert created[0].kwargs == {"device_name": OPENHEAR_DEVICE_NAME}
