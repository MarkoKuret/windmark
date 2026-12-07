---
id: WM-172
title: 'Decide: penalty 360 deadline for heavy boats (wm21 AI fleets finish 4-6 of 10)'
status: Done
assignee:
  - '@ai-quality'
created_date: '2026-10-17 11:28'
updated_date: '2026-12-07 21:57'
labels:
  - decide-later
  - ai
  - wm21
  - beta
dependencies: []
priority: medium
ordinal: 196000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
wm21 needs 70-120 s for a penalty 360 against the 120 s deadline, so AI boats are disqualified (wm7/wm12 fleets finish 9-10 of 10). Options: (a) AI starts its penalty sooner, one rule for all (recommended); (b) deadline scales with the class; (c) wm21 turns faster. Also: smaller wm21 kite (mid girth 1.0, about 283 m2) so it is clearly slower downwind than wm12 in light air?
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Owner picks an option; wm21 AI fleet finishes like wm12
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-08 recommendation: option (a): AI starts its penalty sooner, one rule for all; yes to the smaller wm21 kite if the VPP shows it slower than wm12 in light air.

2026-12-06 @ai-quality: option (a) in progress with WM-247 (measured turn, urgency from it and every pending deadline). Starting sooner alone did not help: forcing every turn urgent gave the same late DSQ (102 vs 101 of 512 boats at 6 kn) with more mark touches.

2026-12-07 owner: settled: the AI starts its penalty turn sooner, one rule for all (being finished in the AI work).

2026-12-07: option (a) merged with WM-247.
<!-- SECTION:NOTES:END -->
