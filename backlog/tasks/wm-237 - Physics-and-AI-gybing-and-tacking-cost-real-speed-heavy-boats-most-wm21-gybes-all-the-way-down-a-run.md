---
id: WM-237
title: >-
  Physics and AI: gybing and tacking cost real speed, heavy boats most (wm21
  gybes all the way down a run)
status: Done
assignee:
  - '@manoeuvre'
created_date: '2026-12-06 17:37'
updated_date: '2026-12-06 18:32'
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
- [x] #1 Measured speed and distance loss per tack and gybe per class, before and after, in the spec
- [x] #2 A wm21 AI run leg gybes only on shifts and the layline (count per leg recorded); lighter classes unchanged in feel
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Root cause: (1) sails changed sides exactly at dead aft, so a wm21 sailing its 179 deg VMG angle (14 kn and up) gybed boom, pole and kite every time the wind crossed the stern, up to 18 times a leg with no gybe decided; the AI helm integral was signed by the wind's side and kicked the helm at each crossing. (2) Sheeting and pole rates were the sportsboat's on every class, so a 12 Metre gybe cost 0.9 s. (3) The AI priced every manoeuvre with a fixed 6 s / 5 s scaled by length. Fix: sails stay by the lee to 20 deg apparent unless turning through a gybe (sails.md 5.4); integral on the sails' side (ai.md 11); crew rates scale with lwl (sails.md 2, VPP, tables regenerated); AI measures tack/gybe loss and turn time per class at load (ai.md 3.1). Tables and gybes per leg before/after in boat.md 7.3 and ai.md 15.1. Open for the owner: tacks and gybes still cost 3 to 5 times less than the keelboat rule of thumb (one length a tack), see WM decide task.
<!-- SECTION:NOTES:END -->
