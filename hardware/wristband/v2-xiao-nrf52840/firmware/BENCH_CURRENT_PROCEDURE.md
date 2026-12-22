# Bench Current-Measurement Procedure (v2 Baseline vs v5 Low-Power Firmware)

Status: **All battery runtime figures for OpenHear remain UNMEASURED estimates until this bench test is completed.**

> **Safety rules (non-negotiable):**
> - Use a **protected 3.7 V LiPo cell only** (internal over-charge, over-discharge, and short-circuit protection).
> - **Disconnect the battery before changing any wiring or moving meter probes.**
> - **Never short `BAT+` to `BAT-`** and never tape or press loose wires onto the XIAO underside pads.
> - **Verify polarity with a multimeter before connecting** (red = `BAT+`, black = `BAT-`).
> - Perform all testing on a clear, non-flammable desk surface while awake — **never while worn or asleep**.

## Equipment needed
- Digital multimeter with a **mA range** (or an inline current logger such as a Nordic Power Profiler Kit II or INA219 breakout).
- Short JST-PH 2-pin inline break-out jumper (cuts ONLY the positive red lead to place the meter in series).
- Fully charged 150 mAh 3.7 V protected LiPo (~4.15–4.20 V) and Mac companion running `live_v2.py`.

## Step-by-step measurement (before & after)

1. **Disconnect USB-C** from the XIAO (battery-only measurement; USB 5 V bypasses the battery rail).
2. **Wire the meter in series with the positive battery lead:**
   - `LiPo red (+) -> Multimeter mA (+) -> Multimeter COM (-) -> XIAO BAT+ pigtail (+)`
   - `LiPo black (-) -> XIAO BAT- pigtail (-)`
   - Set the multimeter to **DC mA** (start on the 200 mA or 400 mA range so a ~66 mA motor peak does not blow a low-mA fuse).
3. **Measure v2 baseline (`openhear_v2_xiao_nrf52840.ino`):**
   - Power on and record **BLE advertising idle current** (after > 15 s idle, once the 8 s timer has elapsed).
   - Connect the Mac companion and record **BLE connected idle current** (silence for 30 s).
   - Trigger 3 short alerts (e.g. knock, voice, doorbell) and note peak pulse current and whether current returns to the idle level after 8 s.
4. **Flash v5 low-power draft (`openhear_v5_xiao_nrf52840_low_power.ino`, `OPENHEAR_ENABLE_USB_SERIAL 0`):**
   - Disconnect battery first, plug USB-C to flash, unplug USB-C, reconnect battery in series with the meter.
   - Repeat the exact same 3 readings (advertising idle, BLE connected idle, post-alert standby after 8 s).
5. **Compute measured runtime estimate & run one full desk discharge test:**
   - `Estimated hours = 130 mAh (usable) / measured_average_mA`.
   - Confirm with one real desk discharge run from 4.2 V to protection cut-off while logging enclosure temperature.
