---
id: WM-224
title: 'VPP: reaching in 16 kn and more too fast, gennaker at 165 deg too slow'
status: In Progress
assignee: []
created_date: '2026-11-10 11:28'
updated_date: '2026-11-10 12:24'
labels:
  - vpp
  - physics
dependencies: []
priority: medium
ordinal: 240000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-11-10 comparison with ORC certificates: best speed at 90 to 135 deg from 16 kn is 8 to 20 % over (wm10 against Dehler 30 OD and Sun Fast 3300, wm12 against Farr 40, wm9 against Etchells at 110 to 120 deg), mostly under the jib, which pushes the kite and code zero crossover deeper than real. The asymmetric kite at 165 deg is 5 to 10 % under ORC (wm7, wm10, wm12, wm16) while 150 and 180 deg agree: the blanketing fade is too early.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Best speed at 90 to 135 deg in 16 to 24 kn within 6 % of the ORC references
- [ ] #2 Gennaker at 165 deg within 4 % of ORC DW165
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-10: the ORC windage (side area on a reach) and friction change left the reference models within 5 % reaching in 16 to 20 kn except the Farr 40 model (+5 to +9 %); the planing stretch stays 0.7 (bias +0.3 % over four planing models). wm10 stays 10 to 20 % over the Sun Fast 3300 from 16 kn: the class is a fifth lighter on a longer waterline (design, not model). Gennaker at 165 deg still 4 to 8 % under ORC on wm12 and wm16: open, the sail coefficients match ORC's table there.
<!-- SECTION:NOTES:END -->
