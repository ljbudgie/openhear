// OpenHear Wristband v2 - "Premium Slim" firmware
// Target board:  Seeed Studio XIAO nRF52840 (or XIAO nRF52840 Sense)
// Toolchain:     Arduino IDE / arduino-cli + Seeed nRF52 mbed-enabled BSP
// Radio stack:   ArduinoBLE (mbed nRF52 BLE stack)
// Haptic stack:  Adafruit DRV2605 Library (open-source, MIT)
//
// Licence: MIT OR Apache-2.0 (matches v1 firmware)
//
// Hardware-verified on 17 Dec 2026: XIAO nRF52840 Sense + Seeed Grove
// DRV2605L Haptic Motor (ERM coin actuator). Boot double-tap vibration and
// BLE advertising init confirmed, and live BLE 3-byte packet delivery for
// all 9 sound classes + silence over Nordic UART RX confirmed. Live
// microphone-to-YAMNet companion audio streaming has NOT yet been verified.
//
// CONTRACT WITH THE REST OF THE OPENHEAR STACK (DO NOT CHANGE):
//   - Same 3-byte BLE haptic packet  [sound_class_id, intensity, pattern_id]
//   - Class IDs 0..9 match stream/haptic_mapper.py:
//     silence, voice, doorbell, alarm, dog, traffic, media, knock,
//     baby_cry, phone. Silence (0) produces no vibration.
//   - Intensity is pre-weighted by the companion; this sketch does not
//     load an audiogram file.
//   - BLE is companion-only; on-wrist haptics MUST never depend on the radio
//   - Local-first: this sketch does not stream audio.
//
// This sketch is the haptic endpoint for a companion running the current
// OpenHear classifier (see wristband/openhear_firmware.py and
// hardware/wristband/firmware/openhear_firmware_v1.py for the v1 path).
//
// Pin map (XIAO nRF52840 Sense; bench wiring used Grove-to-female jumpers):
//   D4 / D5  -> I2C SDA / SCL  (DRV2605L + optional TCA9548A)
//   3V3      -> DRV2605L VIN
//   GND      -> DRV2605L GND
//   D0       -> optional GPIO IRQ from a future second DRV2605L bank
//   onboard  -> PDM mic (Sense only), IMU LSM6DS3TR-C (Sense only)
//   VBUS     -> USB-C 5 V (also routed to magnetic pogo dock pads)
//
// Bench trigger: type '1'..'9' on the USB Serial monitor to play that class
// at MAX_INTENSITY; '0' stops the driver.

#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_DRV2605.h>
#include <ArduinoBLE.h>

// ---- Actuator selection ----------------------------------------------------
// 0 = ERM (Seeed Grove DRV2605L Haptic Motor, ERM coin actuator) - bench default
// 1 = LRA (linear resonant actuator)
#define OPENHEAR_USE_LRA 0

// ============================================================================
// Constants - must match the rest of OpenHear
// ============================================================================
static const char*    DEVICE_NAME         = "OpenHear-v2";
static const uint8_t  MAX_INTENSITY       = 180;   // matches v1 cap
static const uint8_t  NUM_SOUND_CLASSES   = 10;    // canonical IDs in stream/haptic_mapper.py
static const uint8_t  V0_COMPAT_PATTERN   = 240;   // matches v1 firmware
static const uint32_t IDLE_STOP_AFTER_MS  = 8000;  // stop the driver after idle

// Nordic UART Service - matches the OpenHear companion (stream/ble_haptic.py).
// RX is written by the companion with the 3-byte packet; TX is reserved for
// notifications back to the companion.
BLEService        nusService("6E400001-B5A3-F393-E0A9-E50E24DCCA9E");
BLECharacteristic nusRxChar("6E400002-B5A3-F393-E0A9-E50E24DCCA9E", BLEWrite | BLEWriteWithoutResponse, 20);
BLECharacteristic nusTxChar("6E400003-B5A3-F393-E0A9-E50E24DCCA9E", BLENotify, 20);

// ============================================================================
// Haptic effect map - one open-source DRV2605 ROM effect per sound class.
// Index = sound_class_id (0..9). IDs and labels MUST match
// stream/haptic_mapper.py so the companion and the wrist agree.
// Traffic is awareness only and is not a safety feature.
// ============================================================================
struct ClassEffect {
  const char* label;           // human label, for debug only
  uint8_t     primary_effect;  // DRV2605 ROM library effect 1..123 (0 = none)
  uint8_t     accent_effect;   // optional second effect appended after primary
  uint8_t     repeat;          // number of times to play primary
  uint8_t     min_intensity;   // floor (reserved; not yet applied by this sketch)
};

static const ClassEffect CLASS_EFFECTS[NUM_SOUND_CLASSES] = {
  { "silence",   0,  0, 0,  0 },
  { "voice",    14, 17, 1, 40 },
  { "doorbell", 24, 27, 2, 60 },
  { "alarm",    47,  1, 3, 80 },
  { "dog",      16,  0, 1, 40 },
  { "traffic",  48,  3, 2, 90 },
  { "media",    58,  0, 2, 30 },
  { "knock",     1,  0, 1, 50 },
  { "baby_cry", 82, 70, 2, 70 },
  { "phone",    26, 27, 3, 40 }
};

// ============================================================================
// Globals
// ============================================================================
Adafruit_DRV2605 g_drv;
bool     g_drv_present  = false;
uint32_t g_last_event_ms = 0;

// ============================================================================
// Haptic rendering
// ============================================================================
// Render one OpenHear 3-byte packet into DRV2605 waveform slots.
static void render_packet(uint8_t sound_class_id, uint8_t intensity, uint8_t pattern_id) {
  g_last_event_ms = millis();
  if (!g_drv_present) return;

  // Silence: class 0, zero intensity, zero pattern, or an unknown class.
  if (sound_class_id == 0 || sound_class_id >= NUM_SOUND_CLASSES || intensity == 0 || pattern_id == 0) {
    g_drv.stop();
    return;
  }

  if (intensity > MAX_INTENSITY) intensity = MAX_INTENSITY;

  // v0 micro:bit-compatible "shim" pattern -> single strong click
  if (pattern_id == V0_COMPAT_PATTERN) {
    g_drv.setWaveform(0, 1);   // "Strong click 100%"
    g_drv.setWaveform(1, 0);
    g_drv.go();
    return;
  }

  const ClassEffect& fx = CLASS_EFFECTS[sound_class_id];
  uint8_t slot = 0;
  for (uint8_t r = 0; r < fx.repeat && slot < 7; ++r, ++slot) {
    g_drv.setWaveform(slot, fx.primary_effect);
  }
  if (fx.accent_effect != 0 && slot < 7) {
    g_drv.setWaveform(slot++, fx.accent_effect);
  }
  g_drv.setWaveform(slot, 0);  // 0 = end-of-sequence marker
  g_drv.go();
}

// ============================================================================
// Setup / loop
// ============================================================================
void setup() {
  Serial.begin(115200);        // optional USB bench trigger / debug
  Wire.begin();
  Wire.setClock(400000);

  g_drv_present = g_drv.begin();
  if (g_drv_present) {
#if OPENHEAR_USE_LRA
    g_drv.selectLibrary(6);    // LRA library
    g_drv.useLRA();
#else
    g_drv.selectLibrary(1);    // ERM library 1 (Grove Haptic Motor)
    g_drv.useERM();
#endif
    g_drv.setMode(DRV2605_MODE_INTTRIG);

    // Quick double-tap confirmation on boot
    g_drv.setWaveform(0, 10);
    g_drv.setWaveform(1, 0);
    g_drv.go();
  }

  bool ble_ok = BLE.begin();
  if (ble_ok) {
    BLE.setLocalName(DEVICE_NAME);
    BLE.setDeviceName(DEVICE_NAME);
    BLE.setAdvertisedService(nusService);
    nusService.addCharacteristic(nusRxChar);
    nusService.addCharacteristic(nusTxChar);
    BLE.addService(nusService);
    BLE.advertise();
  }

  g_last_event_ms = millis();
}

void loop() {
  BLE.poll();

  if (nusRxChar.written()) {
    int len = nusRxChar.valueLength();
    const uint8_t* data = nusRxChar.value();
    if (len >= 3) {
      render_packet(data[0], data[1], data[2]);
    }
  }

  // Optional USB Serial bench trigger: '0'..'9'
  if (Serial.available()) {
    char c = Serial.read();
    if (c >= '0' && c <= '9') {
      render_packet((uint8_t)(c - '0'), MAX_INTENSITY, 1);
    }
  }

  // Put the DRV2605L in standby after IDLE_STOP_AFTER_MS without an event.
  if (g_drv_present && (millis() - g_last_event_ms > IDLE_STOP_AFTER_MS)) {
    g_drv.stop();
  }
}
