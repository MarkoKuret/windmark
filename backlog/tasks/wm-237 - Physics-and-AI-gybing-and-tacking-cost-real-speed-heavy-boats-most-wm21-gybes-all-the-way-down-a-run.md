---
id: WM-237
title: >-
  Physics and AI: gybing and tacking cost real speed, heavy boats most (wm21
  gybes all the way down a run)
status: In Progress
assignee:
  - '@manoeuvre'
created_date: '2026-12-06 17:37'
updated_date: '2026-12-06 17:38'
labels:
  - beta
  - physics
  - ai
dependencies: []
priority: high
ordinal: 252000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner 2026-12-06: the wm21 AI gybes all the time downwind because that is fastest; unrealistic. Constant gybing must be slower than sailing well. Find with evidence why a manoeuvre costs so little (speed loss and recovery through a gybe in the core vs real heavy keelboats: momentum, rudder drag, sail collapse and refill, kite gybe time) and fix the physics in a grounded way (physics-realism: no arcade cost), then make the AI weigh the manoeuvre loss so it gybes on shifts and laylines only. Spec first (boat.md, sails.md, ai.md).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Measured speed and distance loss per tack and gybe per class, before and after, in the spec
- [ ] #2 A wm21 AI run leg gybes only on shifts and the layline (count per leg recorded); lighter classes unchanged in feel
<!-- AC:END -->
