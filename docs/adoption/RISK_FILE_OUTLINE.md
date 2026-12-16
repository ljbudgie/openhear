# Draft risk file outline

> **Not certified. Starter for an adopter's own clinical safety case.**
> This outline maps common headings from recognised standards to documents an adopter might prepare. It does not claim conformity with any standard. Whether each standard applies depends on the intended purpose of the deployed product and on the adopter's own assessment.

## 1. Scope and intended purpose

- Intended purpose of the deployed product, and who decides it.
- Users, settings and limits.
- Starting point: [../INTENDED_PURPOSE.md](../INTENDED_PURPOSE.md) and [SOFTWARE_INTENDED_PURPOSE.md](SOFTWARE_INTENDED_PURPOSE.md).

## 2. ISO 14971 risk management (medical devices, if applicable)

| ISO 14971 area | Starter in this pack | Adopter adds |
|---|---|---|
| Risk management plan | This outline | Scope, responsibilities, acceptability criteria |
| Hazard identification | [HAZARD_LOG_TEMPLATE.md](HAZARD_LOG_TEMPLATE.md) | Setting-specific hazards |
| Risk estimation and evaluation | Blank columns in the hazard log | Severity, likelihood, acceptability decisions |
| Risk control | Suggested controls in the hazard log | Implemented controls and verification |
| Overall residual risk | Not assessed | Evaluation and benefit-risk judgement |
| Production and post-production | Not started | Feedback, complaints, incident review |

## 3. IEC 62304 software life cycle (medical device software, if applicable)

| IEC 62304 area | What the repository already offers | Adopter adds |
|---|---|---|
| Software development planning | Open development history and changelog | Their own plan for the deployed version |
| Software requirements | Intended purpose, architecture docs | Requirements for their deployment |
| Software architecture and design | [../ARCHITECTURE.md](../ARCHITECTURE.md) | Design changes they make |
| Software verification | Automated tests and bench results | Verification on their versions and hardware |
| Software maintenance | Changelog, issue tracking, security policy | Their maintenance process |

## 4. DCB0129 and DCB0160 clinical risk management (health IT, if applicable)

- DCB0129 applies to manufacturers of health IT systems. An organisation that supplies or adapts the software for health use may need to consider it.
- DCB0160 applies to the health organisation deploying a health IT system.
- Starter material: the hazard log template, which can be adapted into a clinical safety hazard log, and a clinical safety case outline covering intended use, hazards, controls, residual risk and sign-off by a named Clinical Safety Officer.

## 5. Hardware safety, if hardware is built

- Electrical and battery safety depend on whether the finished product is a medical device. Relevant standards may include IEC 60601-1 and IEC 60601-1-11 for medical electrical equipment for home use, or IEC 62368-1 otherwise, and IEC 62133-2 for portable lithium batteries. The adopter should confirm which apply.
- Build records: parts used, versions, inspection results for each unit.

## 6. Records to keep

- Versions of software, firmware and hardware designs.
- Completed hazard log and risk assessments.
- Test results.
- Decisions on intended purpose and regulatory status.
- Incidents and changes.
