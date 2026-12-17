# OpenHear Wristband v2 – “Premium Slim Upgrade” (XIAO nRF52840)

Licences: hardware **CERN-OHL-S-2.0**, code **MIT OR Apache-2.0**, docs **CC-BY-SA-4.0**.

> Daily-wear, Apple-Watch-Ultra / Whoop-4.0-style aids-free wristband on
> the **Seeed Studio XIAO nRF52840 (Sense)** – fully open-source,
> sovereign, local-first, and individually buildable. It uses the same
> 3-byte BLE packet contract and the canonical 10-class IDs in
> `stream/haptic_mapper.py`. Classification runs on a companion device
> (phone or laptop); this wristband is the haptic endpoint.

## Hardware bench milestone (17 Dec 2026)

The v2 firmware now uses **ArduinoBLE** and the **Nordic UART Service**
(`6E400001-B5A3-F393-E0A9-E50E24DCCA9E`) used by the OpenHear companion in
`stream/ble_haptic.py`, with `OPENHEAR_USE_LRA 0` for the Grove ERM coin
motor. On 17 Dec 2026 it was compiled, flashed over UF2 and booted on a
XIAO nRF52840 Sense with a Seeed Grove DRV2605L Haptic Motor: the
standalone ERM buzz test and the firmware boot double-tap were felt.
Live BLE 3-byte packet delivery across all 9 sound classes + silence over
Nordic UART RX (`6E400002-…`) was also verified: each pattern was felt and
reported as distinct and recognisable.

Later on 17 Dec 2026, the full live chain was also verified on macOS
ARM64 (Python 3.9, `bleak==0.22.3`, `sounddevice==0.5.1`, `numpy<2`):
live microphone → local YAMNet (`ai-edge-litert==1.2.0` with the XNNPACK
CPU delegate, `yamnet.tflite` + `stream/data/yamnet_class_map.csv`) →
3-byte BLE packet → `OpenHear-v2` wristband streaming. YAMNet recognised
Knock (92%), Speech (up to 98%), Music (89%), Dog/Bark (up to 92%),
Telephone bell ringing (26%) and Doorbell (99%), and `Ctrl+C` shut the
stream down cleanly into silence. All processing ran 100% locally, with
zero audio leaving the device.

LiPo battery runtime and wrist-case wear testing are **not yet
verified**. Details and the macOS UF2 flash
steps are in [`firmware/README.md`](firmware/README.md#hardware-bench-milestone-17-dec-2026).

## Folder layout

```text
hardware/wristband/v2-xiao-nrf52840/
├── README.md                          ← you are here
├── parametric_wristband_v2.scad       ← rectangular slim case, lid, strap
├── BOM_v2.csv                         ← XIAO-based bill of materials
├── assembly_v2.md                     ← print + no-solder assembly guide
├── print_pack/                        ← drop-in pack for 3D-print services
│   ├── PRINT_ME.md                    ←   one-page print-me card
│   ├── README.md                      ←   pack overview
│   └── stl/                           ←   pre-oriented case + lid STLs
├── firmware/
│   ├── openhear_v2_xiao_nrf52840.ino  ← Arduino + ArduinoBLE, DRV2605L
│   └── README.md                      ← toolchain, GATT contract, bench milestone
└── kicad/
    └── xiao_carrier_v2.md             ← optional open carrier-board notes
```

The v1 (`hardware/wristband/cad/parametric_wristband_v1.scad`,
`hardware/wristband/kicad/`) and v1.5-no-solder
(`hardware/wristband/v1.5-no-solder/`) builds are **kept as legacy
options** alongside v2. micro:bit v2, ESP32-S3, and RP2040 paths are
unchanged.

## Why XIAO nRF52840 is the right v2 foundation

The Seeed XIAO nRF52840 (Sense) is **the closest open-source hardware
not yet in the repo** and the perfect minimal upgrade from the micro:bit v2:

| | micro:bit v2 (v1)        | XIAO nRF52840 Sense (v2)             |
|-|--------------------------|--------------------------------------|
| SoC          | Nordic nRF52833 | **Nordic nRF52840** – direct evolution |
| Footprint    | 51 × 42 mm board | **20 × 17.5 mm** module – fits a 44 × 38 mm wrist case |
| BLE          | BLE 5.0          | **BLE 5.x**, ArduinoBLE / Zephyr-ready |
| Charging     | external          | **onboard LiPo charger** (BQ25101) |
| Mic / IMU    | external          | **onboard PDM mic + IMU** on Sense variant |
| Power        | good              | **excellent** low-power sleep, ideal for all-day wear |
| Lock-in      | none              | **none** – castellated pads, open BSP |

It is a **drop-in evolution** from the nRF52833 in the micro:bit, so the
existing radio and SoftDevice-free Nordic experience carries straight
over. There is nothing in the v2 design that requires a proprietary
binary, cloud service, or vendor-locked tool.

## What v2 delivers

1. **Slim daily-wear form factor** – rectangular 44 × 38 mm case,
   ≤ 12 mm total thickness, matte-black/titanium-look PETG/PA12-CF lid,
   curved wrist underside, 2–3 mm fillets, IP-ish seal-lip lid.
2. **Better haptics** – DRV2605L driving 2–4 LRA coin actuators with an
   open-source ROM-effect waveform per YAMNet class, sandwiched between
   the XIAO and lid for tight wrist coupling and good heat spread.
3. **Lower power** – nRF52840 in event-driven sleep (`__WFE`/`__SEV`),
   DRV2605 in standby after every effect, BLE TX capped at −12 dBm.
   Targets all-day wear on a 300–500 mAh LiPo (e.g. LP502535).
4. **Zero lock-in** – Arduino + **ArduinoBLE** is the default path
   (bench-verified on 17 Dec 2026); a **Zephyr** alternative is documented
   and uses the same 3-byte packet.
5. **No-solder buildable** – the recommended kit pairs the XIAO with the
   Seeed Expansion Board Base + Adafruit DRV2605L STEMMA QT + pre-wired
   LRA + Grove cable + LiPo. Drop in any community-parametric
   Apple-Watch-style TPU band from Printables / MakerWorld via the
   standard 20–22 mm quick-release lugs.
6. **Same software contract** – identical 3-byte BLE packet
   `[sound_class_id, intensity, pattern_id]`, canonical 10-class IDs
   from `stream/haptic_mapper.py` (silence, voice, doorbell, alarm, dog,
   traffic, media, knock, baby_cry, phone), and the same
   `V0_COMPAT_PATTERN = 240` shim for legacy v0 micro:bit packets.
   Intensity is pre-weighted on the companion from the wearer's
   audiogram; this firmware does not load an audiogram file.

## Compatibility matrix

| Build                  | Folder                                      | Status   |
|------------------------|---------------------------------------------|----------|
| Wristband v1 (compact, soldered)             | `hardware/wristband/`                          | Legacy, supported |
| Wristband v1.5 (no-solder, ESP32-S3 / RP2040)| `hardware/wristband/v1.5-no-solder/`           | Legacy, supported |
| **Wristband v2 (slim, XIAO nRF52840)**       | `hardware/wristband/v2-xiao-nrf52840/`         | **New, recommended for daily wear** |

All three speak the same 3-byte BLE packet, so a phone or companion
edge device can drive any of them without code changes.

## Quick start

1. Open `parametric_wristband_v2.scad` in OpenSCAD ≥ 2021.01, tweak the
   parameters at the top (default values are tuned for a 165–185 mm
   wrist), and export the case + lid STLs. **Or skip this step entirely
   and use the ready-to-print package in [`print_pack/`](print_pack/) —
   pre-oriented STLs plus a one-page `PRINT_ME.md` for any FDM print
   service.**
2. Order the parts in `BOM_v2.csv` (no-solder kit is ~£40–£60).
3. Follow `assembly_v2.md`.
4. Flash `firmware/openhear_v2_xiao_nrf52840.ino` with the Arduino IDE.
5. Pair from the existing OpenHear companion app – nothing else changes.

See `assembly_v2.md` for the full safety checklist (unchanged from v1).
