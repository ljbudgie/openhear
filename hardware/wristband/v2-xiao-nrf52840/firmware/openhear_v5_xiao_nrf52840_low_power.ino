// OpenHear Wristband v5 - Low-Power & Silicone-Tuned Firmware (DRAFT)
// Target board:  Seeed Studio XIAO nRF52840 (or XIAO nRF52840 Sense)
// Toolchain:     Arduino IDE / arduino-cli + Seeed nRF52 mbed-enabled BSP (2.9.3)
// Radio stack:   ArduinoBLE (2.1.1)
// Haptic stack:  Adafruit DRV2605 Library (1.2.4) + Adafruit BusIO (1.17.4)
//
// Licence: MIT OR Apache-2.0 (matches v1/v2 firmware)
//
// STATUS: DRAFT — NOT YET BENCH-VERIFIED ON HARDWARE.
// The verified 17 Dec 2026 baseline remains untouched in openhear_v2_xiao_nrf52840.ino.
//
// Key power improvements over v2:
//   1. Sleeps in loop() using BLE.poll(timeout) + delay() (mbed RTOS thread sleep / WFE)
//      instead of spinning at 100% CPU.
//   2. Tracks g_drv_in_standby so idle shutdown runs ONCE instead of spamming 400 kHz I2C
//      on every loop iteration after 8 seconds.
//   3. Puts the TI DRV2605L into real hardware STANDBY (reg 0x01 = 0x40, ~4 uA datasheet)
//      instead of only clearing the GO bit via g_drv.stop().
//   4. Gates USB Serial behind OPENHEAR_ENABLE_USB_SERIAL (default 0 for battery wear)
//      so the USB peripheral and 64 MHz HFCLK are not forced awake on battery.
//   5. Optional conservative LSM6DS3TR-C stillness detection (OPENHEAR_ENABLE_IMU_WEAR_DETECT,
//      default 0) that ONLY lengthens BLE poll interval when stationary — NEVER disables or
//      delays alerts; any incoming BLE packet plays immediately.
//   6. Optional silicone-tuned DRV2605L ROM effect table (OPENHEAR_USE_SILICONE_PATTERNS,
//      default 0 = verified 17 Dec v2 table).
//
// CONTRACT WITH THE REST OF THE OPENHEAR STACK (UNCHANGED):
//   - Same 3-byte BLE haptic packet  [sound_class_id, intensity, pattern_id]
//   - Class IDs 0..9 match stream/haptic_mapper.py:
//     silence, voice, doorbell, alarm, dog, traffic, media, knock,
//     baby_cry, phone. Silence (0) produces no vibration.
//   - OpenHear is for environmental sound awareness only; not a medical device,
//     hearing aid, or safety alarm.

#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_DRV2605.h>
#include <ArduinoBLE.h>

// ---- Compile-time configuration flags --------------------------------------
// 0 = ERM (coin vibration disc / Grove Haptic Motor), 1 = LRA
#define OPENHEAR_USE_LRA                 0

// 0 = battery wear (USB Serial disabled to avoid keeping USB/HFCLK awake)
// 1 = USB bench debugging & '0'..'9' Serial trigger
#define OPENHEAR_ENABLE_USB_SERIAL       0

// 0 = verified 17 Dec 2026 DRV2605L ROM pattern table (default)
// 1 = silicone-tuned pattern set (sharper clicks & spaced pulses for 1.0 mm silicone)
#define OPENHEAR_USE_SILICONE_PATTERNS   0

// 0 = off (default), 1 = conservative onboard LSM6DS3TR-C stillness detection
// NOTE: Stillness ONLY slows BLE poll interval (50 ms -> 250 ms); it NEVER disables
//       or delays incoming alerts. Requires Seeed_Arduino_LSM6DS3 library if enabled.
#define OPENHEAR_ENABLE_IMU_WEAR_DETECT  0

#if OPENHEAR_ENABLE_IMU_WEAR_DETECT
#include <LSM6DS3.h>
#endif

// ============================================================================
// Constants - must match the rest of OpenHear
// ============================================================================
static const char*    DEVICE_NAME              = "OpenHear-v2";
static const uint8_t  MAX_INTENSITY            = 180;   // matches v1/v2 cap
static const uint8_t  NUM_SOUND_CLASSES        = 10;    // canonical IDs in stream/haptic_mapper.py
static const uint8_t  V0_COMPAT_PATTERN        = 240;   // matches v1/v2 firmware
static const uint32_t IDLE_STOP_AFTER_MS       = 8000;  // enter real DRV2605L standby after idle
static const uint8_t  DRV2605_MODE_STANDBY_BIT = 0x40;  // TI DRV2605L reg 0x01 bit 6 = STANDBY

// Sleep intervals (ms): mbed RTOS yields CPU to WFE idle between BLE events
static const uint32_t ACTIVE_POLL_MS           = 50;
static const uint32_t STILL_POLL_MS            = 250;
static const uint32_t STILLNESS_TIMEOUT_MS     = 25UL * 60UL * 1000UL; // 25 min conservative timeout

// Nordic UART Service - matches the OpenHear companion (stream/ble_haptic.py)
BLEService        nusService("6E400001-B5A3-F393-E0A9-E50E24DCCA9E");
BLECharacteristic nusRxChar("6E400002-B5A3-F393-E0A9-E50E24DCCA9E", BLEWrite | BLEWriteWithoutResponse, 20);
BLECharacteristic nusTxChar("6E400003-B5A3-F393-E0A9-E50E24DCCA9E", BLENotify, 20);

// ============================================================================
// Haptic effect map - one open-source DRV2605 ROM effect per sound class.
// Index = sound_class_id (0..9). IDs and labels MUST match stream/haptic_mapper.py.
// Traffic is awareness only and is not a safety feature.
// ============================================================================
struct ClassEffect {
  const char* label;           // human label, for debug only
  uint8_t     primary_effect;  // DRV2605 ROM library effect 1..123 (0 = none)
  uint8_t     accent_effect;   // optional second effect appended after primary
  uint8_t     repeat;          // number of times to play primary
  uint8_t     min_intensity;   // floor (reserved; not yet applied by this sketch)
};

#if OPENHEAR_USE_SILICONE_PATTERNS
// Proposed silicone-tuned pattern set: sharper clicks and spaced bursts that
// survive viscoelastic damping through a 1.0 mm Shore 20A silicone membrane.
static const ClassEffect CLASS_EFFECTS[NUM_SOUND_CLASSES] = {
  { "silence",   0,  0, 0,  0 },
  { "voice",    10,  1, 1, 40 },  // Double Click 100% + Strong Click 100% (crisp tap-tap)
  { "doorbell",  1, 14, 2, 60 },  // Strong Click + Strong Buzz x2 (ding-dong rhythm)
  { "alarm",    47,  1, 3, 80 },  // Buzz 1 100% + Strong Click x3 (urgent cadence)
  { "dog",      12,  0, 1, 40 },  // Triple Click 100% (punchy bark-like burst)
  { "traffic",  52,  1, 2, 90 },  // Pulsing Strong 1 + Strong Click x2 (awareness only)
  { "media",    64,  0, 1, 30 },  // Transition Hum 1 100% (gentle hum, distinct from voice)
  { "knock",     1,  1, 1, 50 },  // Strong Click 100% double-knock
  { "baby_cry", 76, 14, 2, 70 },  // Short Sharp Ramp Up + Strong Buzz x2
  { "phone",    10, 47, 3, 40 }   // Double Click + Buzz x3 (ringing cadence)
};
#else
// Verified 17 Dec 2026 baseline pattern set (default)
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
#endif

// ============================================================================
// Globals
// ============================================================================
Adafruit_DRV2605 g_drv;
bool     g_drv_present     = false;
bool     g_drv_in_standby  = false;
uint32_t g_last_event_ms   = 0;

#if OPENHEAR_ENABLE_IMU_WEAR_DETECT
LSM6DS3  g_imu(I2C_MODE, 0x6A);
bool     g_imu_present     = false;
bool     g_is_still        = false;
uint32_t g_last_motion_ms  = 0;
uint32_t g_last_imu_poll   = 0;
float    g_prev_ax         = 0.0f;
float    g_prev_ay         = 0.0f;
float    g_prev_az         = 0.0f;
#endif

// ============================================================================
// DRV2605L real hardware standby / wake helpers
// ============================================================================
static void drv_enter_standby() {
  if (!g_drv_present || g_drv_in_standby) return;
  g_drv.stop();
  g_drv.writeRegister8(DRV2605_REG_MODE, DRV2605_MODE_STANDBY_BIT);
  g_drv_in_standby = true;
}

static void drv_wake() {
  if (!g_drv_present || !g_drv_in_standby) return;
  g_drv.setMode(DRV2605_MODE_INTTRIG);
  delayMicroseconds(500);  // TI DRV2605L datasheet t_START <= 250 us wake margin
  g_drv_in_standby = false;
}

// ============================================================================
// Haptic rendering
// ============================================================================
static void render_packet(uint8_t sound_class_id, uint8_t intensity, uint8_t pattern_id) {
  g_last_event_ms = millis();
#if OPENHEAR_ENABLE_IMU_WEAR_DETECT
  g_last_motion_ms = g_last_event_ms;
  g_is_still = false;
#endif
  if (!g_drv_present) return;

  // Silence: class 0, zero intensity, zero pattern, or unknown class -> immediate standby
  if (sound_class_id == 0 || sound_class_id >= NUM_SOUND_CLASSES || intensity == 0 || pattern_id == 0) {
    drv_enter_standby();
    return;
  }

  if (intensity > MAX_INTENSITY) intensity = MAX_INTENSITY;

  drv_wake();

  // v0 micro:bit-compatible "shim" pattern -> single strong click
  if (pattern_id == V0_COMPAT_PATTERN) {
    g_drv.setWaveform(0, 1);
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

#if OPENHEAR_ENABLE_IMU_WEAR_DETECT
static void poll_imu_stillness(uint32_t now) {
  if (!g_imu_present || (now - g_last_imu_poll < 2000)) return;
  g_last_imu_poll = now;

  float ax = g_imu.readFloatAccelX();
  float ay = g_imu.readFloatAccelY();
  float az = g_imu.readFloatAccelZ();
  float delta = fabsf(ax - g_prev_ax) + fabsf(ay - g_prev_ay) + fabsf(az - g_prev_az);
  g_prev_ax = ax; g_prev_ay = ay; g_prev_az = az;

  if (delta > 0.06f) {  // ~0.06 g movement threshold
    g_last_motion_ms = now;
    g_is_still = false;
  } else if (now - g_last_motion_ms > STILLNESS_TIMEOUT_MS) {
    g_is_still = true;  // Only slows BLE poll interval; never suppresses alerts!
  }
}
#endif

// ============================================================================
// Setup / loop
// ============================================================================
void setup() {
#if OPENHEAR_ENABLE_USB_SERIAL
  Serial.begin(115200);
#endif

  // Turn off onboard user RGB LEDs explicitly (active-low on XIAO nRF52840)
  pinMode(LED_RED, OUTPUT);   digitalWrite(LED_RED, HIGH);
  pinMode(LED_GREEN, OUTPUT); digitalWrite(LED_GREEN, HIGH);
  pinMode(LED_BLUE, OUTPUT);  digitalWrite(LED_BLUE, HIGH);

  Wire.begin();
  Wire.setClock(400000);

  g_drv_present = g_drv.begin();
  if (g_drv_present) {
#if OPENHEAR_USE_LRA
    g_drv.selectLibrary(6);
    g_drv.useLRA();
#else
    g_drv.selectLibrary(1);
    g_drv.useERM();
#endif
    g_drv.setMode(DRV2605_MODE_INTTRIG);

    // Quick confirmation tap on boot
    g_drv.setWaveform(0, 10);
    g_drv.setWaveform(1, 0);
    g_drv.go();
  }

#if OPENHEAR_ENABLE_IMU_WEAR_DETECT
  g_imu.settings.gyroEnabled = 0;         // Keep gyro powered off to save ~0.9 mA
  g_imu.settings.accelSampleRate = 13;    // 12.5 Hz ultra-low-power ODR
  g_imu_present = (g_imu.begin() == 0);
  g_last_motion_ms = millis();
#endif

  bool ble_ok = BLE.begin();
  if (ble_ok) {
    BLE.setLocalName(DEVICE_NAME);
    BLE.setDeviceName(DEVICE_NAME);
    BLE.setAdvertisingInterval(320);  // 320 * 0.625 ms = 200 ms (calmer than 100 ms default)
    BLE.setAdvertisedService(nusService);
    nusService.addCharacteristic(nusRxChar);
    nusService.addCharacteristic(nusTxChar);
    BLE.addService(nusService);
    BLE.advertise();
  }

  g_last_event_ms = millis();
}

void loop() {
  uint32_t poll_ms = ACTIVE_POLL_MS;
#if OPENHEAR_ENABLE_IMU_WEAR_DETECT
  poll_imu_stillness(millis());
  if (g_is_still) poll_ms = STILL_POLL_MS;
#endif

  // Yield CPU to mbed RTOS idle / WFE instead of spinning at 100%
  BLE.poll(poll_ms);

  if (nusRxChar.written()) {
    int len = nusRxChar.valueLength();
    const uint8_t* data = nusRxChar.value();
    if (len >= 3) {
      render_packet(data[0], data[1], data[2]);
    }
  }

#if OPENHEAR_ENABLE_USB_SERIAL
  if (Serial.available()) {
    char c = Serial.read();
    if (c >= '0' && c <= '9') {
      render_packet((uint8_t)(c - '0'), MAX_INTENSITY, 1);
    }
  }
#endif

  // Enter real DRV2605L hardware STANDBY ONCE after IDLE_STOP_AFTER_MS (no I2C spam!)
  if (g_drv_present && !g_drv_in_standby && (millis() - g_last_event_ms > IDLE_STOP_AFTER_MS)) {
    drv_enter_standby();
  }
}
