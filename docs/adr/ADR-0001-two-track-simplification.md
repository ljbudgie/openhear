# ADR-0001: Two-track simplification

- **Status:** Accepted (direction set by the project founder, 19 December 2026)
- **Date:** 19 December 2026
- **Scope:** Architecture and roadmap for OpenHear as environmental sound awareness. This record does not change the intended purpose in [`docs/INTENDED_PURPOSE.md`](../INTENDED_PURPOSE.md).

## Context

OpenHear turns meaningful everyday sounds (a knock, a doorbell, an alarm, a baby crying) into short, distinct vibration patterns that the person controls. The repository has grown several hardware directions in parallel: the micro:bit v1 wristband, the v1.5 no-solder build, the v2 XIAO nRF52840 Sense wristband, multi-band Bluetooth LE Audio mesh and Auracast ideas, custom carrier PCBs, and exploratory in-ear concepts.

On 17 December 2026 the v2 path was verified on the bench: live microphone, local YAMNet classification on a laptop, the canonical 3-byte BLE packet, and distinct patterns felt on a Seeed Grove DRV2605L haptic board driven by the XIAO nRF52840 Sense (see `CHANGELOG.md`, [Unreleased]).

The main barrier to everyday use is no longer classification quality. It is friction: building, soldering, enclosing, charging and wearing custom hardware every day. Parallel hardware directions spread effort without lowering that friction.

## Decision

Cut OpenHear down to two focused tracks, to maximise real-world adoption and daily wearability.

### Track 1 (primary): zero-hardware iOS + Apple Watch

- **Classification:** 100% local, on-device sound classification on the iPhone using Apple's `SoundAnalysis` framework, with its built-in classifier or a CoreML YAMNet model. No cloud processing and no audio upload or storage.
- **Output:** dual-channel haptics. The iPhone plays patterns through `CoreHaptics` (Taptic Engine), and a paired Apple Watch plays wrist haptics through WatchKit. The Watch can carry the pattern to the wrist when the phone is in a pocket or bag.
- **Why:** no soldering, no enclosure and no separate battery. The devices are already waterproof or water-resistant and have all-day battery life, and anyone with an iPhone and Apple Watch can try OpenHear within minutes.
- **Starting point:** draft PR #106 (`ios-haptics-app`) already contains an iPhone SwiftUI app with the nine firmware patterns, a Core Haptics player and an always-on `SoundAnalysis` listening mode. It has not yet been built in Xcode, and it has no Apple Watch target.

### Track 2: a single open-hardware reference

- **Device:** one sovereign, open hardware reference: the Seeed Studio XIAO nRF52840 Sense with a Seeed Grove DRV2605L haptic motor board and a protected 3.7 V LiPo, in a two-piece 3D-printed wrist case (or a MagSafe or pocket puck form factor using the same electronics).
- **Contract:** it speaks the canonical 3-byte BLE packet `[sound_class_id, intensity, pattern_id]` over the Nordic UART Service RX characteristic (`6E400002-B5A3-F393-E0A9-E50E24DCCA9E`), as used by `stream/ble_haptic.py` and the v2 firmware.
- **Licences:** Apache 2.0 for software and firmware, CERN-OHL-S-2.0 for hardware design files.
- **Why:** users who do not use Apple devices, or who want hardware they fully own and can inspect, are never locked into one vendor's ecosystem.
- **Status:** bench-verified on 17 December 2026. Battery runtime and wrist-case wear are not yet verified, and the redesigned Grove-sized case has not yet been printed or fit-checked.

Both tracks share the same sound classes and pattern vocabulary, so a pattern learned on one track means the same thing on the other.

## Explicitly deferred or dropped

- **Multi-band Bluetooth LE Audio mesh** (including Auracast-based multi-device distribution): deferred. Not needed for single-person environmental sound awareness.
- **Custom multi-actuator carrier PCBs:** dropped from active development. The reference hardware uses off-the-shelf Grove and XIAO boards.
- **Parallel, divergent MCU forks:** dropped. There is one open-hardware reference firmware.
- **Legacy v1 and v1.5 folders** (`wristband/`, `hardware/wristband/v1.5-no-solder/` and related micro:bit material) stay in the repository, archived and unchanged, for reference. They are not under active feature development.

## Consequences

- Effort goes first to a buildable, testable iPhone + Apple Watch prototype, then to finishing the single hardware reference (enclosure, battery, wear testing).
- Documentation and roadmaps that describe deferred directions remain as exploratory notes, clearly separate from the active tracks.
- Platform note: the primary track depends on Apple platforms. Track 2 exists precisely so that this dependence does not become a lock-in.

## Safety and scope

- OpenHear is non-invasive, reversible and local-first. It is for environmental sound awareness only.
- It is not a hearing aid, not a medical device and not a clinical replacement. It is not an emergency or safety alarm.
- Any future direction that is implantable, applies electrical stimulation to skin above safe limits, or makes medical claims would need clinical oversight and regulatory review (UKCA/MDR) before any build. None is in scope here.
