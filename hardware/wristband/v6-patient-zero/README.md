# OpenHear v6 patient-zero wrist case (draft)

Revision: **signal-wire passage, 30 December 2026.** This replaces the earlier v6 case, whose battery tray covered the Grove board's labelled signal pads.

Status: **draft design files only. Not printed, not fit-checked, not assembled.** Built on the unfinished v3 Slim Pebble draft by OpenHear · Lead Engineer (22 December 2026), which was never committed to this repository.

OpenHear is for environmental sound awareness only. It is not a medical device, hearing aid or safety alarm.

Licence: CERN-OHL-S-2.0 (hardware), CC-BY-SA-4.0 (this document).

## Why v6

Raptotype's 30 December 2026 quote asked for room for the battery, a small power switch and the strap fixings, with the motor sitting against the wrist, plus editable CAD as well as the STL. v3 had no switch, held only the 150 mAh cell, and put the Grove board component side up, so its coin motor faced away from the wrist.

## What changed from v3

| Item | v3 Slim Pebble | v6 patient zero |
|---|---|---|
| Battery | 150 mAh, 26 x 21 x 4 mm | 500 mAh protected, 35 x 30 x 5 mm (The Pi Hut), on a 1.0 mm drop-in tray over the Grove board |
| Power switch | none | right-angle SPDT toggle in the wiring end of the XIAO bay, lever through a 5.4 mm hole in the -X wall |
| Motor | Grove component side up, motor faces the lid | Grove turned component side down, motor drops into a floor pocket with 0.8 mm of floor left between motor and wrist |
| XIAO headers | pre-soldered, ~8.5 mm pins hanging down | pins trimmed short (assumed 1.0 mm solder tails) |
| Strap | recessed 22 mm channels | unchanged |
| Size | 45.2 x 57.6 x 17.0 mm | 45.2 x 64.6 x 15.5 mm assembled |

Height is set by the stack over the Grove board: 0.8 mm skin + 3.2 mm motor + 1.6 mm Grove PCB + gaps + 1.0 mm tray + 5.0 mm LiPo + lid-lip clearance + 1.6 mm lid.

## Two build conditions (please check before printing)

1. **The XIAO header pins must be trimmed short.** With the original ~8.5 mm pins the model shows 87.8 mm3 of overlap with the case floor. Set `xiao_pins_trimmed = false` only together with a taller redesign.
2. **The unused Grove socket must be removed** (desoldered) or it stops the motor reaching the floor pocket. With the socket left on, the case grows to 17.9 mm and the socket overlaps the floor (48.0 mm3).

Both are soldering/desoldering jobs for a person with the right tools. Neither has been done or checked on LJ's boards.

## Signal wiring (revised 30 December 2026)

With the Grove DRV2605L board turned motor side down, its labelled GND, VCC, SDA and SCL pads face the battery tray. They are at the same end as the Grove socket, on the opposite face. The earlier v6 design left only 0.3 mm between these pads and the tray, which covers the centres of the pads. Do not use those covered pads for the assembled wiring.

- Four signal wires are soldered to the flat pads left after removing the Grove socket.
- The wires run along the connector end of the board, into a side channel beside the board, and through an 8 mm wide, 2.2 mm high passage below the divider. They emerge between the switch and the XIAO.
- The battery tray remains a continuous barrier between the board and the battery.
- External dimensions remain 45.2 x 64.6 x 15.5 mm. Only the case changed; the lid and tray are unchanged.
- Battery leads still use the existing upper divider notches.

Hold the Grove board with the motor facing you and the motor on the right. Count the four small pads where the socket was, from top to bottom:

| Pad, top to bottom | Grove signal | XIAO |
|---|---|---|
| 1 | GND | GND |
| 2 | VCC | 3V3 |
| 3 | SDA | D4 |
| 4 | SCL | D5 |

The two larger pads at the outer ends are the socket's mounting pads. Do not use them for signals.

![OpenHear v6 wiring diagram](wiring_diagram.png)

1. Disconnect USB and battery before working.
2. After removing the socket, confirm with a multimeter that each exposed pad connects to the correspondingly labelled pad on the back, and that there is no short between adjacent pads.
3. Solder four thin insulated wires, no more than 0.8 mm outside diameter, leading outward toward the end of the board. Check the actual diameter including insulation.
4. Feed the free ends through the passage before lowering the Grove board into the case. Keep the wires below the board and lay them side by side in the side channel.
5. Connect the free ends to the XIAO as shown in the table.
6. Place the tray and battery, insulate joints, and recheck continuity before connecting power.

## Measurements still to confirm on the real parts

- Coin motor height on the Grove board: assumed 3.2 mm (3.4 mm at most).
- Tallest other component on the motor side: assumed 2.2 mm (2.6 mm at most).
- Measure the Grove board and XIAO, including their components, before cutting, desoldering or soldering. Measure the 500 mAh battery, switch and wire when they arrive.
- Grove socket height: assumed 5.6 mm (only matters if the socket stays).
- Switch body: about 8.3 x 9.2 mm from the SMTS series drawing; body length about 8 mm assumed.
- Trimmed pin tail length: assumed 1.0 mm.

Change the matching parameter at the top of the `.scad` file and re-export.

## Files

| File | Purpose |
|---|---|
| `openhear_v6_patient_zero_wrist_case.scad` | Editable parametric OpenSCAD source |
| `stl/openhear_v6_case.stl` | Case, flat on Z = 0, open side up |
| `stl/openhear_v6_lid.stl` | Lid, flat on Z = 0, outer face down |
| `stl/openhear_v6_lipo_tray.stl` | 1.0 mm separator tray between Grove board and LiPo |
| `wiring_diagram.png` | Signal-wire route and pad connections |
| `preview_wiring.png` | View of the revised case and signal wires |
| `validate_v6.py` | Mesh and collision checks, including signal wires |
| `validation.txt` | Output of the checks run on this revision |

Rebuild:

```bash
cd hardware/wristband/v6-patient-zero
for p in case lid lipo_tray; do openscad -o stl/openhear_v6_$p.stl -D "part=\"$p\"" openhear_v6_patient_zero_wrist_case.scad; done
python3 validate_v6.py
```

## Checks run on 30 December 2026

- Case, lid and tray: watertight, one shell each, no open or non-manifold edges, all flat on Z = 0.
- Case ∩ lid, case ∩ tray, lid ∩ tray, enclosure ∩ hardware (Grove with motor, 500 mAh LiPo, XIAO, switch): all 0.0 mm3.
- Floor under the motor pocket: 0.8 mm.
- Four modelled 0.8 mm signal wires: 0.0 mm3 overlap with the enclosure and with the simplified hardware model; no overlap between the modelled wires.
- The new passage has 1.8 mm of material beneath it and 2.1 mm between its roof and the tray.
- The switch hole and the new wire passages have short bridges (42 downward faces flagged). Check the first print and dry-fit it before printing the spare set.

## Print notes

- Black PETG, 0.4 mm nozzle, 0.2 mm layers, at least 4 perimeters, at least 25 % infill, no supports. Do not rotate or rescale.
- Not PLA for wear against the skin.
- 4 x M2 x 6 mm countersunk screws from the top, so the wrist side stays smooth.
- Print one set first and dry-fit the real boards, battery, switch and strap before printing the spare set.
