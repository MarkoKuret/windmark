---
id: WM-244
title: >-
  Decide: make tacks and gybes cost what real keelboats lose (about a length a
  tack)
status: Done
assignee:
  - '@tackloss'
created_date: '2026-12-06 18:32'
updated_date: '2026-12-06 22:00'
labels:
  - decide-later
  - physics
dependencies: []
ordinal: 253000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WM-237 measured every class: a tack costs 0.1 to 0.3 of a boat length (0.6 to 2 s), a kite gybe 0.1 to 0.5 L, against the keelboat rule of thumb of about one length a tack in flat water. The tack is the calibration of boat.md 7.2 (S 0.4 L) and the windage secant of 5.8. Raising it changes the feel of every class, light ones too. Owner: keep, or recalibrate toward the rule of thumb?
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Sourced table of real tack and gybe losses by boat type in boat.md 7.3
- [x] #2 Losses come out of the physics per type (no per-class constant), handling 1.0, flat-water steady speed and the speed in a seaway unchanged
- [x] #3 Before/after per class at 8/12/16 kn in boat.md 7.3; tables regenerated with tools/vpp
- [x] #4 AI still tacks and gybes sensibly (AI_DEV race set)
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-06 owner: yes, recalibrate, but not the same loss for every class: a planing sportsboat gybing at speed loses far less than a big displacement boat; about one boat length per tack sounds right for keelboats, research per type first.

Done (@tackloss): three terms the VPP already computes replace the core's stand-ins (boat.md 5.8): the build-up's exponential tail near the target (accel_k, accel refitted), the hull's own coast table above the target (coast_decel), and the square-law windage (decel_windage_sq). The waves' share of the speed keeps the old response through a new state v_sea (snapshot version 6), so the mean speed in a seaway stays within about 1 % (wmc upwind in a breeze +2 %). Keelboat tacks now 0.5 to 1 length (2.5 to 5 s), dearer in a breeze; wmc 1.1 to 2.5 L; gybes 1 to 2 s for the light boats, 2 to 4 s for the big asymmetric boats, 3 to 5.5 s for wm21 when she turns through the gybe. Research and before/after tables in boat.md 7.3. Quiz scenarios re-set. Follow-ups: WM-260 (cat turns too fast through a tack), WM-261 (AI penalty-turn clear-water test; more rule 21.2 penalties and DSQs in AI races).
<!-- SECTION:NOTES:END -->
