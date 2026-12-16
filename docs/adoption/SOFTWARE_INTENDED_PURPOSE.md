# Software intended purpose: the non-device software parts

This note describes, in plain words, what the software parts of OpenHear do. It sits under the single intended-purpose statement in [../INTENDED_PURPOSE.md](../INTENDED_PURPOSE.md), which remains the only claim for OpenHear:

> OpenHear is a research platform that turns the wearer's own audiogram into haptic patterns for environmental sound awareness. It is not a certified medical device, not a hearing aid, and not a replacement for clinical care.

## The software parts

| Part | Where | What it does |
|---|---|---|
| Sound-recognition library | `stream/sound_classifier.py` and related code | Labels a small set of everyday sounds in audio, such as a doorbell, alarm, knock or voice. |
| Alerting path | `stream/` modules that send haptic packets | Turns a recognised sound class into a short message for a haptic endpoint, such as the wristband. |
| Haptic pattern library | `stream/haptic_mapper.py`, `stream/haptic_primitive.py` | Maps each sound class to a short, distinct vibration pattern. Patterns can be weighted by the person's own audiogram. |
| Living Hearing Profile explainer | `dsp/explain.py`, `dsp/explain_cli.py` | Turns the person's own audiogram into a plain-English record they keep. It does not diagnose. |
| Developer tooling | `scripts/`, `tests/`, bench tools, build guides | Tests, benchmarks and build helpers for developers. |

## Plain statement for these parts

The OpenHear software parts are open-source research tools that recognise a small set of everyday sounds, map them to vibration patterns, and explain a person's own audiogram in plain English. They are offered for research, evaluation and development. They are not intended to diagnose, treat, monitor or compensate for any medical condition.

## Where software can tip into a medical device

In Great Britain, whether software is a medical device depends mainly on its intended purpose, which includes what is said about it in documentation and promotional material. MHRA guidance says: "Simple changes to the description make the difference between a product being considered a device or not." It also notes that the regulations can apply to open-source software, and to products made available free of charge.

So the software could tip into software as a medical device if it, or material about it, presents it as compensating for hearing loss, or if an organisation supplies it to patients for a medical purpose. An adopter who changes the intended purpose becomes responsible for the regulatory position of what they supply.

This note is not a regulatory determination. Only the MHRA can give a view on a specific product and intended purpose.

Source: MHRA, "Medical device stand-alone software including apps", https://www.gov.uk/government/publications/medical-devices-software-applications-apps
