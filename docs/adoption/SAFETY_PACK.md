# Safety pack starter

> **Not certified. Starter for an adopter's own clinical safety case.**
> Nothing in this safety pack has been certified, approved or independently reviewed. It is a starting point that an adopting organisation can adapt for its own risk management and clinical safety work.

OpenHear is a research platform and not a certified medical device. This starter gathers the safety information an NHS or council team is likely to ask for, so they do not have to start from a blank page.

## Contents

- [HAZARD_LOG_TEMPLATE.md](HAZARD_LOG_TEMPLATE.md): a hazard log template with starter rows.
- [RISK_FILE_OUTLINE.md](RISK_FILE_OUTLINE.md): a draft risk file outline mapped to ISO 14971, IEC 62304 and DCB0129.
- Known limitations, below.
- [../../SECURITY.md](../../SECURITY.md): private reporting of security and safety issues.

## Known limitations

- Evidence is technical only: bench tests on recorded clips, with no wearers and no real rooms. See [EVIDENCE.md](EVIDENCE.md).
- Some sound classes are detected less reliably than others. Horn detection is weak, so the traffic pattern is not a safety feature and must not be relied on to warn of a vehicle.
- False alerts occur, and the voice pattern has caused most false alerts in bench testing.
- A missed alert is possible for any class. OpenHear should not be the only means of being alerted to safety-critical sounds such as smoke or fire alarms.
- The v2 wristband is in development and has not been tested with users in a structured study.

## What an adopter would still need to do

- Decide the intended purpose of their deployment and whether it is a medical device.
- Complete their own hazard log, risk assessment and, where applicable, clinical safety case.
- Test the actual hardware and software versions they deploy.
- Put in place information governance, support and incident reporting.
