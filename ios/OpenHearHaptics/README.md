# OpenHear Haptics for iPhone

OpenHear Haptics lets you feel the nine OpenHear wristband vibration patterns on an iPhone, through its Taptic Engine. You can play each pattern, and practise naming them.

It is for environmental sound awareness only. It is not a hearing aid and not a medical device. It plays and teaches the patterns, and it has an always-on listening mode that turns a few meaningful sounds into those vibrations (see "Always-on listening" below).

The "Vehicle warning" pattern is for awareness only. It is not a safety feature and must not be relied on to warn of a vehicle.

## Status

The app compiles in Xcode 16, and its unit tests pass in the iOS Simulator, on GitHub's Macs (`.github/workflows/ios-build.yml`). It has **not** been run on a real iPhone. The Simulator has no vibration motor, so nothing about how it feels has been tested.

## Out mode (no hearing aids, just the phone)

The first tab, **Out**, is for walking around with no hearing aids in, when touch is the only thing telling you about sound. It is environmental sound awareness only. **It will miss sounds. Never use it to decide when to cross a road.**

1. Choose the sounds. "Outside" is alarm or siren, horn, voice and dog. "At home" is alarm, doorbell, knock, baby and phone.
2. **Learn the vibrations**: feel one, name it. First in your hand, then in your pocket, then walking about.
3. **Go out**: two checks have to pass first. You felt a vibration where you carry the phone, and the phone heard you clap.
4. The screen shows one big word for the last sound. Mark it Right or Wrong, or tap "It missed a sound". The walk log can be shared as a spreadsheet. It holds words, times and percentages, never sound or location.
5. **Pocket** blacks out the screen and ignores touches. Hold for two seconds to come back.

### Its own vibrations

| Sound | Feels like | Timing in ms |
|---|---|---|
| Alarm or siren | Fast hammering, repeats every 3 s | 8 beats of 120, one every 200 |
| Horn or reversing beep | One long solid press, repeats every 3 s | 1000 |
| Baby crying | Three long slow wails | 450 x3, one every 800 |
| Doorbell | Ding, dooong | 100, gap 350, 450 |
| Knock | Three quick raps | 70 x3, one every 200 |
| Someone speaking | Hel-lo | 280, gap 280, 280 |
| Dog barking | Woof. Woof. Woof. | 100 x3, one every 600 |
| Phone ringing | Rattle, gap, rattle | (50 x4), gap, (50 x4) |
| Music | Slow waltz | 350, then 100, 100 |
| Sudden loud sound (off by default) | One sharp thump | 90 |
| **Listening has stopped** | One very long buzz that dies away, every 10 s | 2500 |
| Still listening | Two tiny ticks | 30, 30 |

These are **not** the wristband patterns, which is a departure from ADR-0001 (one shared vocabulary) for the project owner to accept or reject. The reason: the wristband patterns use two motors, and a phone has one. By the measure in `RhythmDistance` (0 is identical, 1 is nothing in common), the wristband's doorbell and knock score 0.12 on one motor. The closest pair here scores 0.28. That is arithmetic about rhythm, not a test with people. A connected wristband still gets its own packet.

### It checks itself

With no hearing aids, a dead microphone feels the same as a quiet street. So every second Out mode checks that sound is arriving, that it is not pure silence, and that the classifier is answering. If any of those fails you feel "listening has stopped" every 10 seconds, and the app restarts the microphone. A restart does not count as fixed until real sound and an answer have both arrived.

### Keep it on screen

iOS plays custom vibrations only while the app is on screen. If you press the side button, take a call or open another app, you feel 2 plain buzzes, and from then on plain counts: 5 for urgent (alarm, horn, baby), 3 for door, knock or phone, 1 for anything else. The proximity sensor is not used to turn the screen off, because developers report that iOS can then put the app in the background after a few minutes.

### How well the classifier hears

Apple's classifier on ESC-50 (recorded five-second clips; no pocket, no street, no wearers; not independently reviewed), from `Scripts/bench`. A clip counts if the sound reached the threshold in any window.

| | Siren | Car horn | Baby | Knock | Dog | False alerts: Outside set | False alerts: At home set |
|---|---|---|---|---|---|---|---|
| Apple's default 3 s window, threshold 0.6 | 38/40 | 26/40 | 37/40 | 38/40 | 39/40 | 15/1760 | 11/1760 |
| **Out mode: 1.5 s window, its own thresholds** | 39/40 | 36/40 | 38/40 | 39/40 | 40/40 | 51/1760 | 29/1760 |

Out mode catches more horns and answers sooner, and pays for it with more false alerts.

The Out mode thresholds were chosen on these same clips, so expect worse in real life. ESC-50 has no speech, doorbell or phone clips, so those are unmeasured. Apple does not say what its classifier was trained on, and it may have included clips like these.

### Not yet known

No one has felt these vibrations yet. Still to find out on a real iPhone: whether each one can be told apart in a pocket, how fabric over the microphone changes detection, whether the plain buzzes work with the phone locked, and how long the battery lasts with the screen on.

## Always-on listening

The **Listen** screen has one switch, "Listen for sounds". When it is on, the iPhone's microphone listens all the time and the phone vibrates for these sounds:

| Apple classifier label | Heard as | Pattern |
|---|---|---|
| `knock` | Knock | 7 Knock |
| `door_bell` | Doorbell | 2 Doorbell |
| `smoke_detector` | Smoke or fire alarm | 3 Alarm |
| `siren`, `police_siren`, `ambulance_siren`, `fire_engine_siren`, `civil_defense_siren` | Siren | 3 Alarm |
| `baby_crying` | Baby crying | 8 Baby crying |
| `telephone_bell_ringing`, `ringtone` | Phone ringing | 9 Phone ringing |
| `dog`, `dog_bark`, `dog_bow_wow`, `dog_howl` | Dog barking | 4 Dog barking |
| `speech` | Someone speaking | 1 Someone speaking |
| `car_horn`, `air_horn`, `reverse_beeps`, `vehicle_skidding`, `train_horn` | Vehicle warning | 5 Vehicle warning |
| `music` | Music or TV | 6 Music or TV |

Apple's classifier has no label called "fire alarm" or "door knock". `smoke_detector` is its label for smoke and fire alarms, and `knock` is its label for knocking. The firmware's own keyword table (`stream/sound_classifier.py`) maps the same sounds to the same patterns, and uses the same 0.6 minimum confidence. Everything else the classifier can hear (a slammed door, typing and about 280 other sounds) is ignored.

The five extra classes follow the Mac mapping in `stream/sound_classifier.py` where Apple's classifier has a matching label. Apple has no "tyre squeal", "television" or "radio" label, so traffic here means horns, reversing beeps, skidding and a train horn, and media means music. Apple's plain `telephone` label is left out, because it may include dialling, which the Mac mapping excludes. "Vehicle warning" is awareness only, not a safety feature.

How it works:

1. `Listening/ListeningPipeline.swift`: an `AVAudioEngine` input tap feeds `SNAudioStreamAnalyzer` with a `SNClassifySoundRequest` using Apple's built-in classifier (`.version1`).
2. `Model/SoundListening.swift` (pure Foundation, tested on Linux): the label to pattern table, the confidence threshold (0.6) and the debouncing. The classifier answers about every 0.75 seconds with overlapping windows, so one knock is seen two or three times. After a sound fires, the same pattern stays quiet for a cooldown: knock 2 s, doorbell 4 s, baby crying 6 s, alarm 3 s, phone 2 s, dog 1.5 s, speech 3 s, vehicle warning 2 s, music 3 s. The new cooldowns are chosen so that sounds that carry on, such as speech and music, do not buzz too often. A sound that carries on (an alarm) buzzes again each time the cooldown ends. If two sounds arrive together, the more urgent one goes first (alarm, doorbell, baby crying, knock, phone, dog, speech, vehicle warning, music) and the other comes through on the next answer.
3. `Listening/SoundListener.swift`: the on/off switch, the microphone permission, and restarting after a phone call, a change of headphones or a media reset. The switch stays on between launches.
4. **Last heard**: a live line, for example "Last heard: Doorbell, 12 seconds ago (82% sure)", and the four before it.
5. `Info.plist` has `UIBackgroundModes: audio` and `NSMicrophoneUsageDescription` in plain words, so the app keeps listening when you leave it, with the screen locked or another app open.

What you should know:

1. **iOS shows the orange microphone dot** at the top of the screen whenever the microphone is on, including when OpenHear is in the background. That is iOS, and the app cannot hide it. Switch listening off and the dot goes.
2. **This is an aid, not an emergency alarm.** It can miss a sound and it can hear one that is not there. Do not rely on it for smoke, fire, a baby or any safety need. Keep working smoke alarms with a flashing or vibrating unit if you need one.
3. **Processing happens on the iPhone only.** The microphone audio is passed to Apple's on-device classifier and dropped. No audio is stored and none is sent anywhere. The app has no network code except the optional Bluetooth link to your own wristband. Only the label and confidence of the last five detections are kept in memory, and they are gone when the app closes.
4. **Phone calls and other apps.** If a call or another app takes the microphone, the Listen screen says "Paused" and listening starts again by itself when it ends. Music and podcasts keep playing, because the app mixes with other audio.
5. **Vibrations in the background (to test).** Core Haptics patterns only play while the app is on screen. When another app is in front, the app falls back to the system vibration, which is one fixed buzz, and tells the sounds apart by count and spacing: someone speaking 1, knock 2, doorbell 3, baby crying 4, phone 5, alarm 6 fast ones, dog 2 slower, vehicle warning 1 with a longer gap, music 2 slow (`BuzzPlan` in `Model/SoundListening.swift`). That is a design to test on a real iPhone, not a firmware pattern. If you play on the wristband too, the wristband gets the real pattern either way.
6. The microphone listens only while the switch is on. Battery use is not measured yet.

The `ListeningLabelsTests` test (Mac only) checks that every label above really exists in Apple's classifier.

## What is in the app

1. **Listen.** The switch, a status line, the live "last heard" line, and a short note on the microphone and privacy.
2. **Patterns.** The nine patterns, each with its name, a one-line description, a small left and right timing strip, and a play button. Tap a row to feel it. The strip lights up as it plays.
3. **Practice.** "Name the sound". The app plays a random pattern with nothing on screen to give it away. You choose one of the nine names. It tells you if you were right and what the answer was, and "Feel it again" plays it again. It keeps, for each pattern, how many tries, how many right, and the sound you most often mix it up with. These results stay on the iPhone only. There is a reset button.
4. **Settings.** The strength slider (0 to 180, default 180; the wristband caps strength at 180), the three left and right sharpness values, and the wristband section.

## The nine patterns

Each step is (left motor, right motor, milliseconds). (0,0,ms) is a pause. They are copied from `wristband/openhear_firmware.py`.

| Id | Sound | Steps | Total |
|---|---|---|---|
| 1 | Someone speaking | (1,1,200)(0,0,100) x3 | 900 ms |
| 2 | Doorbell | (1,1,50)(0,0,50) x2 | 200 ms |
| 3 | Alarm | (1,0,30)(0,0,30)(0,1,30)(0,0,30) x4 | 480 ms |
| 4 | Dog barking | (0,1,150) | 150 ms |
| 5 | Vehicle warning | (1,0,300) | 300 ms |
| 6 | Music or TV | (1,1,500)(0,0,500) x2 | 2000 ms |
| 7 | Knock | (1,1,80)(0,0,40)(1,1,40) | 160 ms |
| 8 | Baby crying | (1,1,60)(0,0,40) x4 | 400 ms |
| 9 | Phone ringing | (1,0,100)(0,0,80)(0,1,100)(0,0,80) x3 | 1080 ms |

The table lives in `OpenHearHaptics/Model/Patterns.swift`. The tests in `OpenHearHapticsTests/PatternsTests.swift` check every step and every total. `Scripts/check_patterns.py` runs the firmware's own pattern code and checks it gives the same steps:

```
python3 ios/OpenHearHaptics/Scripts/check_patterns.py
```

## Left and right on a phone with one motor

The wristband has two motors. An iPhone has one. So the app shows left and right as different textures, using Core Haptics sharpness:

1. Left motor only: sharpness 0.2 (soft, dull).
2. Right motor only: sharpness 0.9 (crisp).
3. Both motors: sharpness 0.5.

This is a design choice to test, not part of the wristband firmware. The three defaults are named constants in `OpenHearHaptics/Model/HapticPlan.swift` (`leftOnlySharpness`, `rightOnlySharpness`, `bothSharpness`). You can also change them in Settings while you try them, and put them back with "Restore 0.2, 0.9 and 0.5".

Strength goes from 0 to 180, the most the wristband plays (the v2 firmware caps intensity at 180). The default is 180. A saved strength above 180 from an earlier version is lowered to 180. The phone's vibration strength is the slider value divided by 255.

If the vibration engine stops or resets (for example after a phone call), the app restarts it. A pattern that was cut off part way is played again from the start. If the phone cannot play custom vibrations, the app says so on screen.

## The wristband (switched off until you need it)

Bluetooth is built in but not used until you tap **Connect** in Settings. The app does not even ask for Bluetooth permission before then. Phone vibrations work with Bluetooth off.

1. Tap **Connect**. The app looks for a device that advertises the Nordic UART service (6E400001-B5A3-F393-E0A9-E50E24DCCA9E), or whose name starts with "OpenHear" or "Bangle". It stops looking after 20 seconds.
2. Once connected, it writes to the UART characteristic that accepts writes. It picks by what the characteristic allows, not by its number, because a micro:bit and a Bangle.js use different ones.
3. Turn on **Play on wristband too**. It is off every time the app opens. Each pattern then also sends 3 bytes: sound class id, strength 0 to 180, pattern id. Class id and pattern id are both the pattern's number, 1 to 9.
4. **Send onset ramp to wristband** sends the control packet 255, ramp in milliseconds divided by 2, 1. The ramp can be 0 to 510 ms.
5. The last 20 packets sent are listed in hex, newest first.
6. **Automatic reconnect.** After Connect has been tapped, if the wristband disconnects or an attempt fails, the app tries again by itself until Disconnect is tapped. It first asks iOS to reconnect to the same wristband, which waits until it is back in range, and otherwise looks for it again. The status line says "Lost ..., trying to reconnect". Reconnecting while the app is in the background is limited by iOS, because the app does not use the `bluetooth-central` background mode. Not yet tested.

## Getting it onto your iPhone

Apple only lets an app run on an iPhone if it is signed for that phone. There are four realistic routes. All of them need an Apple ID you can sign in to.

1. **A Mac, a USB cable and a free Apple ID.** This is the route in the steps below. Xcode only runs on a Mac, so you must borrow one (a friend's, a library's, a university's). The app stops opening after 7 days and you re-run it from the Mac.
2. **No Mac of your own: a Windows PC (or a Mac) and a sideloading tool, using the unsigned `.ipa` from CI.** When `.github/workflows/ios-build.yml` runs green, the `app` job uploads `OpenHearHaptics-unsigned-ipa` as a workflow artifact. A tool such as Sideloadly (Windows and Mac, free) or AltStore signs it with your own Apple ID and installs it over USB. The same free Apple ID limits apply: 7 days, then re-sign, 3 sideloaded apps at a time, and the tool wants your Apple ID password, so use it only if you trust it. This has not been tried with this app yet.
3. **Paid Apple Developer Program (about £79 a year in the UK) and TestFlight.** CI can build, sign and upload the app to TestFlight with no Mac on your side, but that needs your developer account, an App Store Connect API key and signing certificates stored as GitHub secrets. Those are not set up and this repository uses no secrets. You then install the free TestFlight app on the iPhone and accept an invite. Builds last 90 days. Enrolment can take a day or more.
4. **A rented cloud Mac** (for example MacinCloud or MacStadium). You can build there with Xcode over remote desktop, but you cannot plug your iPhone into it, so it only helps together with route 3. It is not a good fit on its own.

## Running it on your iPhone from a Mac

You need a Mac, your iPhone and a USB cable. A free Apple ID is enough.

### On the Mac, once

1. Install Xcode from the Mac App Store. Open it once and let it install its extra components.
2. Install Homebrew if you do not have it, from https://brew.sh
3. Install XcodeGen, which makes the Xcode project from `project.yml`:
   ```
   brew install xcodegen
   ```
4. Get the code and make the project:
   ```
   git clone https://github.com/ljbudgie/openhear.git
   cd openhear
   git checkout ios-haptics-app
   cd ios/OpenHearHaptics
   xcodegen generate
   open OpenHearHaptics.xcodeproj
   ```
   Run `xcodegen generate` again whenever `project.yml` changes or files are added. The `.xcodeproj` it makes is not kept in git.
5. In Xcode, go to **Xcode > Settings > Accounts**, press **+**, choose **Apple ID** and sign in with your free Apple ID.
6. In the left sidebar click the blue **OpenHearHaptics** project, then the **OpenHearHaptics** target, then **Signing & Capabilities**. Leave **Automatically manage signing** ticked and choose your name ("Personal Team") under **Team**.
   If Xcode says the bundle identifier is not available, change it slightly, for example add `.lj` to the end, and try again.

### On the iPhone, once

1. Plug the iPhone into the Mac and tap **Trust** if it asks.
2. Turn on Developer Mode: **Settings > Privacy & Security > Developer Mode**, switch it on, and let the iPhone restart. Confirm when it asks. (The Developer Mode option appears after the iPhone has been connected to Xcode.)

### Each time you run it

1. In Xcode, choose your iPhone from the device menu at the top of the window.
2. Press the **Run** button (the triangle), or Command R.
3. The first time, the iPhone may say the developer is not trusted. Go to **Settings > General > VPN & Device Management**, tap your Apple ID under Developer App, and tap **Trust**. Then run it again from Xcode.

### The 7 day limit

With a free Apple ID, an app you install from Xcode stops opening after 7 days. To keep using it, plug the iPhone in and press **Run** in Xcode again. Your settings and practice results are kept. A paid Apple Developer account removes this limit, but you do not need one.

## Building and testing in CI

`.github/workflows/ios-build.yml` runs on a Mac for every pull request that touches `ios/`. The classifier bench runs only when the workflow is started by hand. It uses no secrets and no signing. It runs `xcodegen generate`, then:

1. builds for the generic iOS Simulator;
2. runs the XCTests on an iPhone simulator;
3. builds Release for a generic iOS device with `CODE_SIGNING_ALLOWED=NO`, and uploads the unsigned `.ipa` as an artifact.

## Building and testing from the command line (Mac only)

The Simulator has no vibration motor, so on the Simulator the app shows the "cannot play custom vibrations" notice. That is expected. Check listening on a real iPhone, where the microphone and the Taptic Engine are real.

```
cd ios/OpenHearHaptics
xcodegen generate
xcrun simctl list devices available | grep iPhone
xcodebuild -project OpenHearHaptics.xcodeproj -scheme OpenHearHaptics \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO build test
```

Replace `iPhone 16` with any iPhone name from the list.

## Files

1. `project.yml`: the XcodeGen project definition. iOS 17 or later, iPhone only, portrait.
2. `Support/Info.plist`: app settings, including the microphone message, the audio background mode and the Bluetooth message "OpenHear connects to your wristband to play sound patterns on it."
3. `OpenHearHaptics/Model/`: the pattern table, the haptic plan and sharpness constants, the packet format and the practice scores. No Apple-only frameworks, so these build and test anywhere.
3. (listening) `OpenHearHaptics/Listening/`: the microphone and SoundAnalysis pipeline, the listener and the background buzzer.
4. `OpenHearHaptics/Haptics/HapticPlayer.swift`: Core Haptics playback.
5. `OpenHearHaptics/Bluetooth/WristbandBluetooth.swift`: the wristband link.
6. `OpenHearHaptics/Views/`: the Patterns, Practice and Settings screens. All text uses Dynamic Type and every control has a VoiceOver label.
7. `OpenHearHapticsTests/`: XCTests for the patterns, packets, practice scores, listening rules, debouncing and "last heard" wording. `ListeningLabelsTests` needs a Mac.
8. `Scripts/check_patterns.py`: checks the table against the firmware.
