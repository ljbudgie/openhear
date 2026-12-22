# OpenHear Android companion (draft)

**Draft. Built on Linux, never installed on a phone, never tested against a wristband.**

OpenHear is for environmental sound awareness. It is not a hearing aid, not a
medical device and not a safety alarm. It can miss a sound and it can react to
one that is not there.

This is a small Android app that lets a phone do what LJ's Mac does today:
listen with the microphone, classify sounds with YAMNet on the device, and send
the wristband the same 3-byte Bluetooth packet. It is a separate app from the
`mobile/` scaffold, which is an unfinished audio-processing project and is not
changed by this draft.

## What it does

1. **Microphone.** `AudioRecord`, 16 kHz mono, 16-bit PCM, read in windows of
   15,600 samples (0.975 s), the same window as `stream/sound_classifier.py`.
2. **YAMNet on the phone.** MediaPipe Audio Classifier
   (`com.google.mediapipe:tasks-audio:0.10.21`) with
   `app/src/main/assets/yamnet.tflite` (the MediaPipe YAMNet bundle, sha256
   `4d8b4a53282dc83ef04e3e7dbc4fbc98082e34e44ed798e16c3a0cdd4c584faf`). Its
   embedded label list is identical to `stream/data/yamnet_class_map.csv`.
3. **Same mapping as the Mac.** `core/.../LabelMapper.kt` is a port of
   `map_label_to_sound_key` and `classify_scores` from
   `stream/sound_classifier.py`: whole-word keywords, the six-label traffic
   allowlist, the DTMF exclusion and the 0.20 classifier floor. A unit test
   checks all 521 YAMNet labels against a table generated from the Python module.
4. **Same thresholds and cooldowns as the Mac policy.**
   `core/.../AlertGate.kt` follows `stream/haptic_policy.py`: minimum
   confidence 0.6, then a per-class cooldown of alarm 800 ms, doorbell 1200 ms,
   voice 1000 ms, dog 1500 ms, traffic 2000 ms, media 3000 ms, and 1500 ms for
   any other class.
5. **Foreground service.** `ListeningService` is a foreground service of type
   `microphone|connectedDevice` with an ongoing notification and a Stop action.
   It is started only by the Start button while the app is open, because Android
   does not allow a microphone foreground service to start from the background.
   It is not restarted by the system if it is killed (`START_NOT_STICKY`).
6. **Bluetooth.** `WristbandBleClient` scans for the name `OpenHear-v2` or the
   Nordic UART service `6E400001-B5A3-F393-E0A9-E50E24DCCA9E`, connects, and
   writes `[sound_class_id, intensity, pattern_id]` to
   `6E400002-B5A3-F393-E0A9-E50E24DCCA9E` with response. Intensity is clamped
   to 180, the firmware's `MAX_INTENSITY`, and 180 is the default. After a
   disconnect it scans again after 1, 2, 4, 8, then 10 seconds, until the user
   disconnects. Packets sent while disconnected are dropped, not queued.
7. **Privacy.** Audio is classified on the phone and discarded. The manifest
   removes the `INTERNET` and `ACCESS_NETWORK_STATE` permissions that
   MediaPipe's dependencies declare, so the installed app has no network access.

Classes: 0 silence, 1 voice, 2 doorbell, 3 alarm, 4 dog, 5 traffic, 6 media,
7 knock, 8 baby_cry, 9 phone. Class id and pattern id are the same number.

## One difference from the Mac runtime, stated plainly

In `stream/haptic_policy.py`, `PRIORITY` lists only silence, media, traffic,
dog, voice, doorbell and alarm. Knock, baby_cry and phone are missing, so
`priority_of()` returns 0 for them and `HapticPolicy.decide()` marks them
`not_actionable`. As written, the Mac runtime in `stream/wristband_runtime.py`
therefore never sends a packet for knock, baby crying or a ringing phone. This
companion lets all nine non-silence classes fire, with the 1500 ms fallback
cooldown for those three, because the canonical class list runs from 0 to 9 and
the v2 firmware plays a pattern for each. Setting
`AlertGate(matchMacPriorityTable = true)` reproduces the Mac behaviour. Whether
the Python policy should be changed is a separate decision.

The iPhone draft (PR #106) uses longer cooldowns for its four classes (knock
2 s, doorbell 4 s, baby crying 6 s, alarm 3 s). This app follows the Mac values.

The Mac runtime also scales intensity by audiogram and confidence. This app
sends the strength chosen on the slider instead, because it has no audiogram.

## Layout

```
android-companion/
  core/   pure Kotlin/JVM: SoundClasses, WristbandPacket, LabelMapper,
          AlertGate, AlertPipeline, ReconnectPolicy, and their unit tests
  app/    Android: MainActivity, ListeningService, YamnetClassifier,
          WristbandBleClient, manifest, YAMNet model
```

## Build

Needs JDK 17 or newer and, for the app, the Android SDK (platform 35,
build tools 35). `local.properties` with `sdk.dir=...` or `ANDROID_HOME`.

```
cd android-companion
./gradlew :core:test          # unit tests, no Android SDK needed
./gradlew :app:assembleDebug  # debug APK in app/build/outputs/apk/debug/
./gradlew :app:lintDebug
```

## Tested here

- `:core:test`: 29 unit tests, all passing (packet format and 180 cap, class
  ids, all 521 label mappings against the Python reference, confidence gate,
  cooldowns, pipeline output, reconnect back-off).
- `:app:assembleDebug`: builds with JDK 21, AGP 8.7.3, Kotlin 2.0.21 and
  Gradle 8.9. `:app:lintDebug`: no errors, 19 warnings (mostly hardcoded
  strings and newer-version notices).

## Not tested

- Nothing has run on an Android phone or emulator.
- Microphone capture, YAMNet through MediaPipe on a device, permission prompts,
  and the foreground service on Android 14 and 15.
- Bluetooth scanning, connecting, writing and reconnecting to `OpenHear-v2`.
- Background behaviour, manufacturers' battery savers, and battery use.
- Accuracy of YAMNet on a phone microphone compared with the Mac.
