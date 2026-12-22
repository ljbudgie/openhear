"""Contract test: v2 and v5 XIAO firmware class IDs match stream.haptic_mapper.

The Arduino sketches are not compiled in CI. This test parses every
CLASS_EFFECTS table in both sketches so the canonical 10-class IDs cannot
drift silently from the Python mapper.
"""

from __future__ import annotations

import re
from pathlib import Path

import pytest

from stream.haptic_mapper import SOUND_CLASS_IDS

FIRMWARE_DIR = (
    Path(__file__).resolve().parents[1]
    / "hardware"
    / "wristband"
    / "v2-xiao-nrf52840"
    / "firmware"
)
FIRMWARE_PATHS = [
    FIRMWARE_DIR / "openhear_v2_xiao_nrf52840.ino",
    FIRMWARE_DIR / "openhear_v5_xiao_nrf52840_low_power.ino",
]

_NUM_CLASSES_RE = re.compile(
    r"static const uint8_t\s+NUM_SOUND_CLASSES\s*=\s*(\d+)\s*;"
)
_TABLE_RE = re.compile(
    r"static const ClassEffect CLASS_EFFECTS\[NUM_SOUND_CLASSES\]\s*=\s*\{(.*?)\};",
    re.DOTALL,
)
_ENTRY_RE = re.compile(
    r'\{\s*"(?P<label>[a-z_]+)"\s*,'
    r"\s*(?P<primary>\d+)\s*,"
    r"\s*(?P<accent>\d+)\s*,"
    r"\s*(?P<repeat>\d+)\s*,"
    r"\s*(?P<min_intensity>\d+)\s*\}"
)


def _parse_firmware_class_tables(source: str) -> tuple[int, list[list[dict[str, str | int]]]]:
    num_match = _NUM_CLASSES_RE.search(source)
    assert num_match is not None, "NUM_SOUND_CLASSES not found in XIAO sketch"
    declared = int(num_match.group(1))

    tables: list[list[dict[str, str | int]]] = []
    for table_match in _TABLE_RE.finditer(source):
        entries: list[dict[str, str | int]] = []
        for match in _ENTRY_RE.finditer(table_match.group(1)):
            entries.append(
                {
                    "label": match.group("label"),
                    "primary": int(match.group("primary")),
                    "accent": int(match.group("accent")),
                    "repeat": int(match.group("repeat")),
                    "min_intensity": int(match.group("min_intensity")),
                }
            )
        tables.append(entries)
    assert tables, "CLASS_EFFECTS table not found in XIAO sketch"
    return declared, tables


@pytest.mark.parametrize("fw_path", FIRMWARE_PATHS, ids=lambda p: p.name)
def test_firmware_source_is_present(fw_path: Path):
    assert fw_path.is_file(), f"missing firmware sketch at {fw_path}"


@pytest.mark.parametrize("fw_path", FIRMWARE_PATHS, ids=lambda p: p.name)
def test_firmware_class_ids_match_haptic_mapper(fw_path: Path):
    declared, tables = _parse_firmware_class_tables(fw_path.read_text(encoding="utf-8"))

    assert declared == len(SOUND_CLASS_IDS)
    by_id = {profile_id: name for name, profile_id in SOUND_CLASS_IDS.items()}
    expected_labels = [by_id[i] for i in range(declared)]

    for entries in tables:
        assert len(entries) == declared
        firmware_labels = [entry["label"] for entry in entries]
        assert firmware_labels == expected_labels
        for index, entry in enumerate(entries):
            assert SOUND_CLASS_IDS[str(entry["label"])] == index


@pytest.mark.parametrize("fw_path", FIRMWARE_PATHS, ids=lambda p: p.name)
def test_firmware_silence_has_no_vibration(fw_path: Path):
    _, tables = _parse_firmware_class_tables(fw_path.read_text(encoding="utf-8"))
    for entries in tables:
        silence = entries[SOUND_CLASS_IDS["silence"]]
        assert silence["label"] == "silence"
        assert silence["primary"] == 0
        assert silence["accent"] == 0
        assert silence["repeat"] == 0
