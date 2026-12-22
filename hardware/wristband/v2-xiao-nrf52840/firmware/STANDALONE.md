# OpenHear v2 — Standalone Mode (No Phone)

This standalone path is **experimental**. It is not the shipped OpenHear
classifier and not the primary v2 firmware path. The recommended v2 path
classifies on a companion device and uses `openhear_v2_xiao_nrf52840.ino`
as the haptic endpoint.

OpenHear is for **environmental sound awareness** only. It is not a hearing
aid, not a medical device and not a safety alarm. It can miss a sound and
it can react to a sound that is not there, so it must not be relied on for
smoke, fire, carbon monoxide, a baby, or any other safety need.

**Status:** this sketch cannot be built from the repository as it stands.
It includes an Edge Impulse model library
(`openhear-classifier_inferencing.h`) that is not committed, and no model
has been trained for it. It has not been compiled, flashed or tested on a
wrist.

This guide describes the experiment of running the microphone, a small
classifier and the haptic drivers on the wristband itself, without a phone,
app or Bluetooth connection for normal use.

---

## What this experiment tries to do

The wristband turns some environmental sounds into vibration patterns on
the wrist, as an extra cue that the wearer can choose to use:

- **Different patterns for different sounds** — each class has its own
  pattern, so sounds can be told apart by feel.
- **Motor choice as a cue** — alarm alternates left and right motors;
  vehicle fires the left motor only. This is a design choice to tell
  patterns apart, not a measurement of where a sound comes from.
- **Seek mode** — an experimental gesture mode: flick your wrist sharply,
  then rotate. It looks for a rise in microphone level as you turn.
- **Per-class intensity table** — each class has its own vibration strength
  in a fixed table. The table is scaled from one example audiogram, as a
  personal starting point chosen by the wearer. It does not compensate for
  hearing, and it is not a fitting.

---

## How it works (plain English)

```
  Microphone  →  Classifier  →  Intensity table  →  Haptic patterns
  (on wrist)     (on wrist)      (per class)         (left + right motor)
```

1. The onboard PDM microphone listens continuously.
2. A tiny AI model (trained in ~20 minutes, runs locally on the chip)
   recognises what it hears from **10 categories**.
3. A fixed per-class intensity table in the firmware sets the vibration
   strength. Its values are scaled from one example audiogram
   (burgess_2021.json) and can be changed and re-flashed.
4. Two DRV2605L drivers fire the left and right LRA motors independently
   with a pattern for each sound class. The verified v2 bench build uses a
   single Grove DRV2605L with an ERM coin motor.

---

## Step 1 — Train your classifier (~25 minutes, free)

### 1.1 Set up Edge Impulse

1. Go to **https://edgeimpulse.com** — create a free account.
2. **Create new project** → name it `openhear-classifier`.
3. **Data acquisition → Upload existing data**.
4. Upload audio samples for each of the **10 classes** below.
   Each class needs at least 20–30 clips (1–3 seconds each).

| Class | What to find | Free source |
|---|---|---|
| `voice` | People talking | Mozilla Common Voice, FreeSound |
| `alarm` | Fire alarms, beeping | FreeSound (search "alarm") |
| `doorbell` | Door chimes | FreeSound (search "doorbell") |
| `baby_cry` | Infant crying | FreeSound (search "baby cry") |
| `vehicle` | Cars, engines, traffic | FreeSound (search "car engine") |
| `appliance` | Kettle, microwave beeps | FreeSound (search "beep") |
| `dog_bark` | Dog barking, howling | FreeSound (search "dog bark") |
| `phone_ring` | Phone ringing, ringtones | FreeSound (search "phone ring") |
| `music_tv` | Music, TV, radio | FreeSound (search "music") |
| `ambient` | Quiet room, background noise | Record ~30s of silence at home |

**Label order matters.** In the Edge Impulse UI, ensure the labels sort
alphabetically — the firmware class IDs (0–9) map to alphabetical order:
`alarm=1, ambient=9, appliance=5, baby_cry=3, dog_bark=6, doorbell=2,
music_tv=8, phone_ring=7, vehicle=4, voice=0`.

If Edge Impulse sorts differently, adjust the `CLASS_*` constants at the
top of `openhear_v2_standalone.ino` to match.

### 1.2 Build the impulse

5. **Impulse design:**
   - Add **Audio (MFCCs)** as the processing block (16kHz, 1s window).
   - Add **Classification (Keras)** as the learning block.
   - **Save impulse**.

6. **MFCC → Save parameters → Generate features**. Wait ~2 min.

7. **Classifier → Start training**. Wait ~5 min.
   Aim for >85% accuracy. If lower, add more samples per class.

8. **Deployment → Arduino library → Build**. Download the `.zip`.

9. Arduino IDE: **Sketch → Include Library → Add .ZIP Library**.

---

## Step 2 — Flash the firmware (5 minutes)

1. Open `openhear_v2_standalone.ino` in Arduino IDE.
2. Check the `#include` line matches your exported library name.
3. **Library Manager** — install **Seeed_Arduino_LSM6DS3** (for the IMU)
   in addition to the Adafruit DRV2605 library from before.
4. If you only have **one DRV2605L** (not two), set `#define DUAL_MOTOR false`
   near the top of the sketch. Spatial encoding falls back to single-motor.
5. Connect the XIAO nRF52840 Sense via USB-C.
6. **Tools → Board → XIAO nRF52840 Sense (mbed-enabled)**.
7. Click **Upload**.
8. When it finishes, the wristband plays two short taps — it's running.

---

## Step 3 — That's it

Put it on. You'll feel:

| Sound | Motor(s) | Pattern |
|---|---|---|
| Someone speaking nearby | Both | Gentle sustained buzz |
| Alarm / smoke detector | Left then Right (×3) | Urgent alternating — use seek mode |
| Doorbell | Both | Double knock tap |
| Baby crying | Right only | Rising ramp |
| Vehicle / engine | Left only | Single long pulse |
| Appliance (kettle, microwave) | Both | Short double-click |
| Dog barking | Right only | Medium pulse |
| Phone ringing | Left then Right (×2) | Ring cadence |
| Music / TV | Both | Slow soft pulse ×2 |

Ambient and silence produce nothing.

---

## Step 4 — Seek mode (experimental, untested)

When you want to locate a sound:

1. **Flick your wrist sharply upward** (a quick raise-and-stop gesture).
   A short single buzz confirms seek mode is on.
2. **Slowly rotate your body** to face different directions.
3. When the wristband detects that ambient amplitude is climbing —
   meaning you're removing your body shadow from the mic — it fires
   **two quick double-taps** on both motors: you're facing the source.
4. Seek mode runs for 5 seconds then exits automatically.

The idea is that an omnidirectional mic may pick up slightly more signal
once your body stops blocking the sound, and that the IMU can tell
rotation from other movement. This has not been tested, and it may not
give a reliable direction. Treat seek mode as an experiment only.

---

## Step 5 — Two-motor setup (for full spatial encoding)

The v2 assembly guide supports **two DRV2605L drivers**. To add the second:

1. Get a second **Adafruit DRV2605L STEMMA QT breakout**.
2. **Open the ADDR solder jumper** on the back — this changes its I2C
   address from 0x5A to 0x5B.
3. Daisy-chain it via a second STEMMA QT cable to the first DRV2605L's
   OUT port (or directly to the expansion board's second Grove I2C port).
4. Plug the second LRA motor into the second driver's screw terminal.

The firmware auto-detects the second driver on boot. If only one is
present, it runs single-motor mode with no config changes needed.

---

## Changing the intensity table

The intensity table in `openhear_v2_standalone.ino` is scaled from one
example audiogram, burgess_2021.json, as a personal starting point. It is
not hearing compensation. To recalculate it:

For each sound class, average the hearing loss (dB HL) across the
frequencies that class mainly occupies, then apply:
`intensity = (average_loss_dB / 100) * 180`

| Class | Main frequencies | Average these thresholds |
|---|---|---|
| voice | 500–2000 Hz | 500, 1000, 1500, 2000 Hz |
| alarm | 2000–4000 Hz | 2000, 3000, 4000 Hz |
| doorbell | 800–2000 Hz | 1000, 1500, 2000 Hz |
| baby_cry | 500–4000 Hz | 500, 1000, 2000, 4000 Hz |
| vehicle | 100–500 Hz | 125, 250, 500 Hz |
| appliance | 1000–3000 Hz | 1000, 1500, 2000, 3000 Hz |
| dog_bark | 500–1000 Hz | 500, 1000 Hz |
| phone_ring | 1000–2000 Hz | 1000, 1500, 2000 Hz |
| music_tv | 500–2000 Hz | 500, 1000, 1500, 2000 Hz |
| ambient | — | use 100 (fixed low-priority) |

Round to the nearest whole number and update `AUDIOGRAM_INTENSITY[]`.
Re-flash.

---

## Adjusting sensitivity

- **`CONFIDENCE_THRESHOLD`** (default `0.75`) — raise to `0.85` if you're
  getting false triggers; lower to `0.65` if it's missing real sounds.
- **`MIN_GAP_MS`** (default `1500`) — minimum ms between haptic fires.
- **`SEEK_GAIN_THRESHOLD`** (default `1.15`) — how much louder the sound
  needs to get as you rotate before "found it" fires. Raise if outdoor
  wind causes false positives.
- **`WRIST_FLICK_G`** (default `2.2`) — G-force needed to trigger seek mode.
  Lower to `1.8` if it's hard to trigger; raise to `2.5` if it fires during
  normal arm movement.

---

## Battery life estimate

On a 400 mAh LiPo (LP502535) with dual motors and IMU running, the earlier
estimate was **10–15 hours**. This has **not been measured**, and neither
has the current drawn by the microphone or the classifier. Treat it as
unverified until the bench current procedure (`BENCH_CURRENT_PROCEDURE.md`)
has been run.

---

*OpenHear v2 Standalone — Licence: MIT OR Apache-2.0 (firmware),
CC-BY-SA-4.0 (docs). Experimental. For environmental sound awareness only:
not a hearing aid, not a medical device and not a safety alarm.*
