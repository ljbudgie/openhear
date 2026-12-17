# OpenHear Wristband v2 firmware – XIAO nRF52840

Licence: MIT OR Apache-2.0 (matches v1).

This folder contains the **primary firmware path for v2**: an Arduino sketch
targeting the Seeed Studio **XIAO nRF52840** / **XIAO nRF52840 Sense** using
the open-source **ArduinoBLE** library (mbed nRF52 BLE stack) and the
open-source **Adafruit DRV2605 Library** for ERM or LRA haptics.

> **Status (17 Dec 2026):** this sketch was compiled and flashed to a
> XIAO nRF52840 Sense driving a Seeed Grove DRV2605L Haptic Motor (ERM
> coin actuator) on the bench. See
> [Hardware bench milestone (17 Dec 2026)](#hardware-bench-milestone-17-dec-2026).
> Live BLE 3-byte packet delivery for all 9 sound classes and silence
> was verified on the bench, and later the same day live
> microphone → local YAMNet → `OpenHear-v2` streaming was verified from a
> macOS ARM64 companion. LiPo runtime and wrist-case wear testing are not
> yet verified.

An optional standalone sketch (`openhear_v2_standalone.ino`) is
**experimental**. It is not the shipped classifier and is not the
primary v2 path. See `STANDALONE.md`.

A Zephyr alternative is described at the bottom for users who prefer the
nRF Connect SDK / Zephyr RTOS path. Both implementations honour the same
**3-byte BLE packet contract** (`[sound_class_id, intensity, pattern_id]`)
as `wristband/openhear_firmware.py` and
`hardware/wristband/firmware/openhear_firmware_v1.py`, so a companion running the current OpenHear classifier can drive v2
with the same packet and the canonical 10-class IDs in
`stream/haptic_mapper.py`.

## Toolchain – Arduino IDE (recommended starter)

1. Install **Arduino IDE 2.x**.
2. In *Preferences → Additional Boards Manager URLs* add:

   ```
   https://files.seeedstudio.com/arduino/package_seeeduino_boards_index.json
   ```

3. *Boards Manager* → install **Seeed nRF52 mbed-enabled Boards**.
4. *Tools → Board* → **XIAO nRF52840 Sense (mbed-enabled)**.
5. *Library Manager* → install:
   - **ArduinoBLE** (verified with 2.1.1)
   - **Adafruit DRV2605 Library** (verified with 1.2.4)
   - **Adafruit BusIO** (auto pulled; verified with 1.17.4)
6. Open `openhear_v2_xiao_nrf52840.ino`, select the right serial port, click *Upload*.
   If the serial upload times out on macOS, use the
   [UF2 flash path](#flashing-on-macos-uf2-drag-and-drop) below.
7. First boot plays a short double-tap vibration and advertises as
   `OpenHear-v2` on the Nordic UART Service used by the OpenHear companion
   (`stream/ble_haptic.py`).

Verified board package: **Seeed nRF52 mbed-enabled Boards**
(`Seeeduino:mbed`) 2.9.3. Verified build size: 331,592 bytes flash (40 %)
and 71,696 bytes RAM (30 %).

With `arduino-cli` the same build is:

```bash
arduino-cli core install Seeeduino:mbed
arduino-cli lib install ArduinoBLE "Adafruit DRV2605 Library"
arduino-cli compile --fqbn Seeeduino:mbed:xiaonRF52840Sense --output-dir build .
```

### Actuator type: `OPENHEAR_USE_LRA`

```cpp
#define OPENHEAR_USE_LRA 0   // 0 = ERM (default), 1 = LRA
```

- `0` (default, bench-verified): ERM. Selects DRV2605 library 1 and
  `useERM()`. Matches the Seeed Grove DRV2605L Haptic Motor (ERM coin
  actuator).
- `1`: LRA. Selects DRV2605 library 6 and `useLRA()`. Not yet verified on
  hardware.

### Flashing on macOS (UF2 drag-and-drop)

On macOS the serial DFU upload used by the Seeed mbed core can fail with
`No data received on serial port. Not able to proceed.` The UF2 bootloader
drive avoids this:

1. Compile the sketch so a `.hex` is produced (for example into `build/`
   with `--output-dir`).
2. Double-tap the tiny reset button next to the USB-C port. A drive named
   `XIAO-SENSE` mounts.
3. Convert the `.hex` to `.uf2` and copy it onto the drive:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/microsoft/uf2/master/utils/uf2conv.py -o /tmp/uf2conv.py
   curl -fsSL https://raw.githubusercontent.com/microsoft/uf2/master/utils/uf2families.json -o /tmp/uf2families.json
   python3 /tmp/uf2conv.py -f 0xADA52840 -c -o /tmp/openhear_v2.uf2 build/openhear_v2_xiao_nrf52840.ino.hex
   cp /tmp/openhear_v2.uf2 /Volumes/XIAO-SENSE/
   ```

4. The drive disconnects and the board reboots into the new firmware
   (macOS may show a "Disk Not Ejected Properly" notice; that is expected).

## BLE GATT contract

The firmware exposes the **Nordic UART Service**, matching the OpenHear
companion in `stream/ble_haptic.py`.

| Service / Characteristic | UUID | Direction | Payload |
|---|---|---|---|
| Nordic UART Service | `6E400001-B5A3-F393-E0A9-E50E24DCCA9E` | – | – |
| RX characteristic   | `6E400002-B5A3-F393-E0A9-E50E24DCCA9E` | Write / Write-No-Response | **3 bytes**: `[sound_class_id, intensity, pattern_id]` |
| TX characteristic   | `6E400003-B5A3-F393-E0A9-E50E24DCCA9E` | Notify | reserved for messages back to the companion |

The earlier `6f68656172-…` OpenHear service and config characteristic are no
longer used by this sketch. The 3-byte packet format is unchanged.

`sound_class_id` ∈ `0..9` matches the canonical class IDs in
`stream/haptic_mapper.py` (0 is silence and must produce no vibration).
`pattern_id == 240` (`V0_COMPAT_PATTERN`) triggers the same legacy
micro:bit v0 shim behaviour as the v1 firmware.

## Haptic waveform map

The default class → DRV2605 ROM-effect mapping lives in `CLASS_EFFECTS[]`
inside the sketch. IDs and labels must match `stream/haptic_mapper.py`.
Intensity is pre-weighted on the companion; this sketch does not load an
audiogram. The traffic pattern is awareness only and is not a safety
feature.

| ID | Class      | Primary effect (DRV2605 ROM)      | Notes |
|----|------------|------------------------------------|-------|
| 0  | silence    | none                               | no vibration |
| 1  | voice      | 14 “Strong Buzz 60%”               | sustained, gentle |
| 2  | doorbell   | 24 + 27 (sharp + double-click)     | two sharp pulses |
| 3  | alarm      | 47 “Buzz 1 – 100%” ×3              | urgent, repeated |
| 4  | dog        | 16 “Sharp Click 60%”               | single short pulse |
| 5  | traffic    | 48 “Buzz 2 – 80%”                  | awareness only, not a safety feature |
| 6  | media      | 58 “Long Buzz, No Stop” ×2         | slow, low-priority |
| 7  | knock      | 1 “Strong Click 100%”              | short single pulse |
| 8  | baby_cry   | 82 long ramp                       | rising attention |
| 9  | phone      | 26 short double-click ×3           | repeating short pulse |

These are open-source effect IDs baked into the DRV2605 ROM (no proprietary
firmware download required). Swap freely without touching the BLE contract.

## Power-optimised sleep modes

The sketch follows three rules to hit an all-day target on a 300–500 mAh cell:

1. **DRV2605 standby when idle.** `g_drv.stop()` is called on the
   silence packet and after the idle timer (`IDLE_STOP_AFTER_MS`, 8 s
   default).

The previous NimBLE version of this sketch also used a `__WFE()` /
`__SEV()` wait and capped TX power at −12 dBm. Neither is implemented in
the current `ArduinoBLE` sketch, so the all-day battery target is not yet
supported by firmware measurements. LiPo runtime has not been measured.

Optional next steps for power tuning:

- Disable USB CDC in production builds (the current sketch keeps USB Serial for the optional bench trigger).
- Lower advertising interval to 200 ms once paired.
- Move PDM mic capture (XIAO Sense) to event-driven mode; the v2 firmware
  does **not** stream audio – classification still happens on the phone or
  companion edge device, matching the existing OpenHear architecture.

## Hardware bench milestone (17 Dec 2026)

**Verified on hardware**

- Hardware: Seeed Studio **XIAO nRF52840 Sense** + Seeed **Grove DRV2605L
  Haptic Motor** (ERM coin actuator), wired with Grove-to-female jumpers:
  `GND` → GND, `3V3` → VIN, `D4` → SDA, `D5` → SCL.
- Build: compiled cleanly with `arduino-cli` using
  `Seeeduino:mbed@2.9.3`, `ArduinoBLE@2.1.1`,
  `Adafruit DRV2605 Library@1.2.4` and `Adafruit BusIO@1.17.4`.
  Size: 331,592 bytes flash (40 %), 71,696 bytes RAM (30 %).
- Flash: via UF2 (`uf2conv.py -f 0xADA52840`) copied to the
  `XIAO-SENSE` drive on macOS, bypassing the macOS serial-DFU timeout.
- Standalone ERM buzz test (DRV2605L ROM effect 47 every 2 s) felt on the
  bench.
- Full OpenHear v2 firmware: boot double-tap vibration felt, and BLE
  advertising initialised (`BLE.begin()` path in `setup()`).
- Live BLE 3-byte packet delivery across all 9 sound classes + silence
  over Nordic UART RX (`6E400002-B5A3-F393-E0A9-E50E24DCCA9E`). A MacBook
  Air running `bleak==0.22.3` discovered `OpenHear-v2` over BLE,
  connected, and wrote packets `[class_id, 180, 1]` with GATT write
  confirmation (`response=True`) for `1` voice, `2` doorbell, `3` alarm,
  `4` dog, `5` traffic, `6` media, `7` knock, `8` baby_cry and `9` phone,
  then `0` silence, 2.5 s apart. Each pattern was felt on the Grove
  DRV2605L ERM board and reported as distinct and recognisable. This
  bench script looked up the device by the name `OpenHear-v2`.

**Live macOS ARM64 YAMNet companion milestone (17 Dec 2026)**

Later on 17 Dec 2026 the end-to-end live chain was verified: live
microphone → local YAMNet (`ai-edge-litert==1.2.0` with the XNNPACK CPU
delegate, using `yamnet.tflite` and `stream/data/yamnet_class_map.csv`)
→ 3-byte BLE packet → `OpenHear-v2` wristband. The companion was a
macOS ARM64 MacBook Air running Python 3.9, `bleak==0.22.3`,
`sounddevice==0.5.1` and `numpy<2`. YAMNet recognised:

| Sound | YAMNet label | Peak confidence |
| --- | --- | --- |
| Knock | Knock | 92% |
| Speech | Speech | up to 98% |
| Music | Music | 89% |
| Dog | Dog / Bark | up to 92% |
| Phone | Telephone bell ringing | 26% |
| Doorbell | Doorbell | 99% |

Stopping with `Ctrl+C` shut the stream down cleanly and silenced the
motor. All classification ran 100% locally on the companion, with zero
audio leaving the device.

- Device name: the firmware advertises as `OpenHear-v2`, while
  `stream/ble_haptic.py` defaults to `OpenHear`. `stream/wristband_runtime.py`
  now accepts `--device-name OpenHear-v2`; without the flag it keeps the
  default `OpenHear`, so existing setups are unchanged. Code that builds
  `OpenHearBLEClient` directly can pass `device_name="OpenHear-v2"`.
- LiteRT on macOS ARM64: pin `ai-edge-litert==1.2.0`. A newer macOS ARM64
  wheel failed to import with a missing-library rpath error
  (`Library not loaded: @rpath/libpywrap_litert_common.dylib`).

**Not yet verified**

- LiPo battery runtime.
- Wrist-case wear testing.

OpenHear is for environmental sound awareness only.

## Zephyr alternative (advanced)

For builders on the **nRF Connect SDK** / **Zephyr** path:

- Board target: `xiao_ble` (Zephyr ships an official board definition for
  the XIAO nRF52840 Sense as of NCS ≥ 2.5).
- Use `samples/bluetooth/peripheral` as a template; add the Nordic UART Service
  with the UUIDs above and a write callback that calls
  the same `render_packet()` logic.
- Drive the DRV2605L with `drivers/i2c` + the open-source
  `zephyr/drivers/sensor/drv2605` register definitions (or port the
  Adafruit driver – it is ~200 lines of register writes).
- Power: enable `CONFIG_PM_DEVICE=y`, `CONFIG_BT_CTLR_TX_PWR_MINUS_12=y`,
  and use `pm_state_force(0u, &(struct pm_state_info){PM_STATE_SUSPEND_TO_IDLE,…})`
  in the idle hook.

The Zephyr build remains 100 % open-source and does not require any
proprietary SoftDevice binary.

## Safety reminders (unchanged from v1)

- Cap intensity to 180 / 255 in firmware; do not raise without thermal data.
- Stop on numbness, pain, skin heat, dizziness, or headache.
- Keep skin-side surface below 40 °C; derate at 38 °C.
- BLE is **companion-only**; on-wrist haptics must work with the radio off.
