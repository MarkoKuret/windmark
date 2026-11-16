---
id: WM-223
title: >-
  VPP: upwind and close-reach speeds 8 to 14 % under ORC on every class (wm16
  worst)
status: In Progress
assignee: []
created_date: '2026-11-10 11:28'
updated_date: '2026-11-10 12:25'
labels:
  - vpp
  - physics
dependencies: []
priority: high
ordinal: 239000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-11-10 comparison of data/perf against 2026 ORC certificates (public feed data.orc.org, DownRMS json): beat VMG is 8 to 14 % low on wm7 (Melges 24), wm10 (Dehler 30 OD), wm12 (Farr 40), wm16 (TP52), and the beat angle 3 to 5 deg wide (40 to 42 against 36 to 38). wm16 is 6 to 14 % under the TP52 at every angle and wind although it is lighter with the same sail area. wm9 (Etchells) and wm21 (12 mR) are within 2 to 7 %. Force balance of the Farr 40 reference model at ORC's own beat speed: drive short of resistance by 18 to 26 %. Windage checked against ORC Table 5.10 and is not the cause. Suspects left: effective draft (0.75 T at 18 deg heel), residuary near Fn 0.35, rig lift/drag when flattened.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Beat VMG of the Farr 40, Melges 24 and a TP52 reference model within 4 % of their ORC certificates, beat angle within 2 deg
- [ ] #2 wm16 within 5 % of the TP52 certificates from 52 to 150 deg, 6 to 20 kn
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-10: windage per element at its own height (ORC Table 5.10), ORC wind profile (z0 5 mm), ORC friction lines, sailing length for overhangs; wm16 keel fin slimmed. Seven reference models: beat within 3 to 4 % (TP52 model 7 %), mean of all rows within 1.5 % on five, 3 to 4 % on the TP52 and Sun Fast models. wm16 is 3 % under the TP52 on average (beat 7 %), was 6 to 14 %. The criteria asked 4 % on the beat and 5 % for wm16 per row: met on average, not in every cell (see tools/vpp/analysis/classes_2026-11.md, Open).
<!-- SECTION:NOTES:END -->
