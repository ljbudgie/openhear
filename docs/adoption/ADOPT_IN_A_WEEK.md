# Adopt OpenHear in a week

A guide for NHS audiology or ENT teams, trust digital and innovation leads, Health Innovation Network teams, and council sensory services who want to see whether OpenHear could help their service.

It is written as a gift: a suggested route that costs nothing but a little time. Adapt it to your own governance. Nothing here is advice to deploy OpenHear with patients.

Start with the software only. The wristband is in development, and software evaluation avoids hardware questions until you know whether the idea is useful to you.

## Before you start

- Read the intended purpose: [../INTENDED_PURPOSE.md](../INTENDED_PURPOSE.md).
- Read the software intended purpose: [SOFTWARE_INTENDED_PURPOSE.md](SOFTWARE_INTENDED_PURPOSE.md).
- Read the licence position: [LICENCE.md](LICENCE.md).
- Decide who in your team will own the evaluation.

## Day 1: Understand it

- Read [START_HERE.md](../../START_HERE.md) and the top of the [README](../../README.md).
- Note what OpenHear does: it recognises a small set of everyday sounds and maps each to a short vibration pattern. It does not amplify sound.
- Note what it is not: not a hearing aid, not a certified medical device, research only.
- Write down the question you want to answer, for example: "Could this help people we support who miss the doorbell or smoke alarm?"

## Day 2: Run it

- Download the repository and install the Python requirements, following the README.
- Run the test suite with `pytest -q` to confirm it works on your machine.
- Run the classifier on recorded example sounds, following the bench documentation in [../BENCH_RESULTS.md](../BENCH_RESULTS.md).
- Check that recognition runs locally and that nothing is sent to a cloud.

## Day 3: Look at safety and evidence

- Read [EVIDENCE.md](EVIDENCE.md) and the weak classes in the bench results. For example, horn detection is weak, so the traffic pattern is not a safety feature.
- Open [HAZARD_LOG_TEMPLATE.md](HAZARD_LOG_TEMPLATE.md) and [RISK_FILE_OUTLINE.md](RISK_FILE_OUTLINE.md). Mark which rows apply to your setting and add your own.
- Ask your clinical safety officer or equivalent what your organisation would need before any use with service users.

## Day 4: Look at hardware and cost, if relevant

- Read the v2 wristband [README](../../hardware/wristband/v2-xiao-nrf52840/README.md) and assembly guide.
- Review [BILL_OF_MATERIALS_COSTED.md](BILL_OF_MATERIALS_COSTED.md). Costs are estimates from May 2026.
- If you would print cases, check your organisation's rules on making devices or parts, and who would be responsible for the finished unit.

## Day 5: Decide and record

- Record what you found: what worked, what did not, and what you would need next.
- Decide whether to stop, to keep evaluating, or to explore a research or evaluation partnership.
- If useful, email the author with questions or findings: lewisjames@theburgessprinciple.com. Email only.

## What this week does not do

- It does not make OpenHear approved, certified or endorsed by your organisation or the NHS.
- It does not replace your organisation's procurement, information governance, clinical safety or medical device processes.
- It does not provide evidence of benefit to users. That would need a properly governed study.
